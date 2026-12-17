-- Migration 411: owners change their space's name themselves, and we
-- approve it with one click.
--
-- Jonathan, 17 Dec 2026, after The Spot asked to be renamed The Spot
-- Lombok: a name change was a message, then five hand edits on the
-- page. Now, in Settings > Your space, the owner presses Change, types
-- the new name and sends it for checking. The control centre shows it
-- under Owner changes, old name struck through and the new one beside
-- it. Approve puts it on the page: the name, the heading, the title in
-- Google and the browser tab, the short description and the prices
-- heading (scripts/webflow_sync.py, rename_fields). The web address
-- stays the same. Reject keeps the old name and the note reaches the
-- owner. Mock-up approved by Jonathan.
--
--   venues.name_requested(_at, _by): the name waiting for us.
--   venues.name_page_from: the name the page had, until the page sync
--     has put the new one on (then cleared).
--   owner_request_name(venue, name)       the owner sends it
--   admin_owner_name_changes()            the control centre's list
--   admin_owner_name_decide(venue, yes, note)  Approve or Reject
--   owner_venues() now also returns name_requested.

alter table public.venues
  add column if not exists name_requested    text,
  add column if not exists name_requested_at timestamptz,
  add column if not exists name_requested_by text,
  add column if not exists name_page_from    text;

create or replace function public.owner_request_name(p_venue uuid, p_name text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  em  text := public.owner_email();
  v   public.venues%rowtype;
  n   text := btrim(regexp_replace(coalesce(p_name, ''), '\s+', ' ', 'g'));
begin
  if em is null then
    raise exception 'Please sign in.';
  end if;
  select * into v from public.venues
   where id = p_venue and lower(coalesce(listing_owner_email, '')) = em;
  if not found then
    raise exception 'This space is not on your account.';
  end if;
  if char_length(n) < 2 then
    raise exception 'Please write the new name.';
  end if;
  if char_length(n) > 80 then
    raise exception 'Please keep the name under 80 characters.';
  end if;
  -- Back to the name it has: nothing waits any more.
  if lower(n) = lower(btrim(v.name)) then
    update public.venues
       set name_requested = null, name_requested_at = null, name_requested_by = null
     where id = p_venue;
    return jsonb_build_object('name', v.name, 'requested', null);
  end if;
  update public.venues
     set name_requested = n, name_requested_at = now(), name_requested_by = em
   where id = p_venue;
  begin
    perform public.notify_phone(
      'Owner changes to review',
      v.name || ': the owner wants the name changed to "' || n || '". Review in Owner changes.',
      'pencil');
  exception when others then null; end;
  return jsonb_build_object('name', v.name, 'requested', n);
end $$;
revoke all on function public.owner_request_name(uuid, text) from public, anon;
grant execute on function public.owner_request_name(uuid, text) to authenticated;

create or replace function public.admin_owner_name_changes()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'admin only';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'kind', 'name',
             'id', 'name:' || v.id,
             'venue_id', v.id,
             'name', v.name,
             'requested', v.name_requested,
             'requested_at', v.name_requested_at,
             'requested_by', v.name_requested_by,
             'owner_name', v.listing_owner_name,
             'type', v.type,
             'place', concat_ws(', ',
                        (select lo.name from public.webflow_locations lo where lo.id = v.webflow_location_id),
                        (select r.name from public.webflow_regions r where r.id = v.webflow_region_id)),
             'has_page', v.webflow_cms_id is not null)
           order by v.name_requested_at)
      from public.venues v
     where v.name_requested is not null), '[]'::jsonb);
end $$;
revoke all on function public.admin_owner_name_changes() from public, anon;
grant execute on function public.admin_owner_name_changes() to authenticated;

create or replace function public.admin_owner_name_decide(p_venue uuid, p_approve boolean, p_note text default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v     public.venues%rowtype;
  em    text;
  url   text;
  acct  text;
  space text;
  subj  text;
  body  text;
  kind  text;
  cta_label text;
  cta_url   text;
  note  text := nullif(left(btrim(coalesce(p_note, '')), 2500), '');
  sig   text := E'\n\nJonathan\nNomadwise, https://www.nomadwise.io';
begin
  if not public.is_admin() then
    raise exception 'admin only';
  end if;
  select * into v from public.venues where id = p_venue;
  if not found or v.name_requested is null then
    raise exception 'This name change is not waiting any more.';
  end if;
  if not p_approve and note is null then
    raise exception 'Write a short note for the owner.';
  end if;
  em := lower(coalesce(v.name_requested_by, v.listing_owner_email, ''));

  if p_approve then
    update public.venues
       set name_page_from = case when webflow_cms_id is not null
                                 then coalesce(name_page_from, name) end,
           name = v.name_requested,
           name_requested = null, name_requested_at = null, name_requested_by = null,
           listing_sync_requested_at = case when webflow_cms_id is not null
                                            then now() else listing_sync_requested_at end,
           listing_synced_at = case when webflow_cms_id is not null
                                    then null else listing_synced_at end,
           listing_sync_error = null
     where id = p_venue;
    space := v.name_requested;
  else
    update public.venues
       set name_requested = null, name_requested_at = null, name_requested_by = null
     where id = p_venue;
    space := v.name;
  end if;

  if em = '' then
    return jsonb_build_object('venue_id', p_venue, 'name', space, 'emailed', false);
  end if;

  -- The same emails as an owner's other changes (owner_draft_emails).
  begin
    url := public.owner_page_url(p_venue);
    acct := 'https://nomadmaps.io/owner?email='
            || replace(replace(em, '+', '%2B'), '@', '%40');
    if p_approve then
      kind := 'changes_live';
      cta_label := case when url is not null then 'See my page' else 'Open my Owner account' end;
      cta_url := coalesce(url, acct);
      subj := case when url is not null
                   then 'Your changes to ' || space || ' are on the page'
                   else 'Your changes to ' || space || ' are approved' end;
      body := 'Hi,' || E'\n\n'
           || 'Thank you for updating ' || space || '. '
           || case when url is not null
                   then 'Your new name is going onto the page now; give it a few minutes to show. '
                        || 'Your web address stays the same, so links to your page keep working.'
                   else 'Your new name is approved and saved. It will be on your page '
                        || 'when it goes live, and we will email you the link then.' end
           || E'\n\n' || 'Anything else to change, it is all in your [Owner account](' || acct || ').'
           || sig;
    else
      kind := 'changes_back';
      cta_label := 'Open my Owner account'; cta_url := acct;
      subj := 'A quick note about your changes to ' || space;
      body := 'Hi,' || E'\n\n'
           || 'Thank you for updating ' || space || '. Before we change the name on '
           || 'the page, we have a small suggestion.'
           || E'\n\n' || note
           || E'\n\n' || 'You can send a new name from Settings in your Owner account: ' || acct
           || E'\n\n' || 'Any questions, just reply to this email.'
           || sig;
    end if;
    begin
      perform public.pm_set_model(kind,
        case kind when 'changes_live' then 'changes-live' else 'changes-returned' end,
        jsonb_build_object('first_name', public.owner_first_name(p_venue, em), 'space_name', space, 'space_kind', '',
          'page_url', coalesce(url, ''), 'has_page', url is not null, 'no_page_yet', url is null,
          'owner_url', 'https://nomadmaps.io/owner', 'cta_url', cta_url,
          'owner_email', em, 'owner_signin_url', acct,
          'is_gmail', (em like '%@gmail.com' or em like '%@googlemail.com'),
          'review_note', coalesce(note, '')));
    exception when others then null; end;
    perform public.send_owner_email(em, subj, body, kind, 'name:' || p_venue::text, cta_label, cta_url);
  exception when others then
    begin
      insert into public.owner_emails (kind, to_email, subject, ref, status, error)
      values ('owner_name_email', em, 'Name change email', 'name:' || p_venue::text,
              'failed', left(sqlerrm, 300));
    exception when others then null; end;
  end;
  return jsonb_build_object('venue_id', p_venue, 'name', space, 'emailed', true);
end $$;
revoke all on function public.admin_owner_name_decide(uuid, boolean, text) from public, anon;
grant execute on function public.admin_owner_name_decide(uuid, boolean, text) to authenticated;

-- The Owner account shows the name that waits.
do $$
declare
  d text := pg_get_functiondef('public.owner_venues()'::regprocedure);
begin
  if strpos(d, 'name_requested') > 0 then
    return;
  end if;
  if (length(d) - length(replace(d, '''name'', v.name,', ''))) / length('''name'', v.name,') <> 1 then
    raise exception 'owner_venues: the name line was not found once';
  end if;
  execute replace(d, '''name'', v.name,',
                  '''name'', v.name,' || E'\n      ''name_requested'', v.name_requested,');
end $$;

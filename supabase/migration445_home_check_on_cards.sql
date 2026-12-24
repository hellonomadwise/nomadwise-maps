-- Migration 445: a coliving home is no longer asked the coworking
-- question (Jonathan, 24 Dec 2026, Outsite San Diego Golden Hill: "for
-- coliving why is this showing red?"). Safe to run twice.
--   * The website check (day passes, desks) skips coliving homes: it
--     always failed them, and each one cost a Claude call.
--   * Their card shows our own coliving check instead (Coliving,
--     Found): fine, on hold and why, or what is still to confirm.
do $$
declare d text;
begin
  d := pg_get_functiondef('public.listing_check_auto(integer)'::regprocedure);
  if d not like '%migration 445%' then
    if strpos(d, 'where x.website_status = ''queued''') = 0 then raise exception '445: auto'; end if;
    d := replace(d, 'where x.website_status = ''queued''',
      'where x.website_status = ''queued''
       and x.type is distinct from ''coliving''  -- migration 445');
    execute d;
  end if;
  d := pg_get_functiondef('public.listing_check_ask(uuid)'::regprocedure);
  if d not like '%migration 445%' then
    if strpos(d, 'raise exception ''No such space.'';
  end if;') = 0 then raise exception '445: ask'; end if;
    d := replace(d, 'raise exception ''No such space.'';
  end if;', 'raise exception ''No such space.'';
  end if;
  if v.type = ''coliving'' then  -- migration 445
    raise exception ''A coliving home has its own check, under Coliving.'';
  end if;');
    execute d;
  end if;
end $$;

create or replace function public.admin_listing_checks_latest()
 returns jsonb language plpgsql stable security definer set search_path to 'public'
as $function$
begin
  if not coalesce(public.is_admin(), false) then
    raise exception 'founders only';
  end if;
  return jsonb_build_object(
    'checks', coalesce((
      select jsonb_object_agg(t.venue_id, t.j) from (
        select distinct on (q.venue_id) q.venue_id::text as venue_id,
               q.answer || jsonb_strip_nulls(jsonb_build_object(
                 'check', q.id, 'at', q.done_at, 'feedback', q.feedback)) as j
          from public.listing_checks q
          join public.venues x on x.id = q.venue_id
         where x.website_status = 'queued'
           and x.type is distinct from 'coliving'
           and q.done_at is not null and q.error is null and q.answer is not null
         order by q.venue_id, q.done_at desc) t), '{}'::jsonb)
      || coalesce((
      select jsonb_object_agg(h.venue_id, h.j) from (
        select x.id::text as venue_id, jsonb_build_object(
                 'verdict', case when c.note ilike 'on hold%' then 'home_hold'
                                 when k.bad is not null then 'home_look'
                                 else 'home' end,
                 'reason', case when c.note ilike 'on hold%'
                                then regexp_replace(c.note, '^on hold:?\s*', '', 'i') else '' end,
                 'fails', coalesce(k.bad, '[]'::jsonb),
                 'unsure', coalesce(k.unsure, '[]'::jsonb),
                 'website', coalesce(c.website, x.website)) as j
          from public.venues x
          join lateral (select * from public.coliving_candidates y
                         where y.venue_id = x.id order by y.created_at desc limit 1) c on true
          left join lateral (
            select jsonb_agg(m.label order by m.sort) filter (where c.ticks -> m.key ->> 'is' = 'no') as bad,
                   jsonb_agg(m.label order by m.sort) filter (where c.ticks -> m.key ->> 'is' = 'unsure') as unsure
              from public.coliving_criteria m where m.kind = 'must') k on true
         where x.website_status = 'queued' and x.type = 'coliving') h), '{}'::jsonb),
    'waiting', coalesce((
      select jsonb_agg(distinct q.venue_id::text)
        from public.listing_checks q
        join public.venues x on x.id = q.venue_id
       where x.website_status = 'queued' and x.type is distinct from 'coliving'
         and q.done_at is null), '[]'::jsonb));
end $function$;

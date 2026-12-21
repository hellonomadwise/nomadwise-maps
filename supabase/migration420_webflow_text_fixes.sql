-- Quinn's word fixes (21 Dec 2026): small find-and-replace corrections
-- to any Webflow CMS item (articles, listings, other collections),
-- written by the website push (webflow_sync.py --push-only) within
-- minutes. Each row replaces every copy of old_text with new_text in
-- one field. The field's text before the change is kept, so a fix can
-- be undone by hand. A fix whose old_text is no longer there is marked
-- not_found and nothing is written.
create table if not exists public.webflow_text_fixes (
  id bigserial primary key,
  collection_id text not null,
  item_id text not null,
  field text not null,
  old_text text not null,
  new_text text not null,
  note text,
  status text not null default 'pending'
    check (status in ('pending', 'done', 'not_found', 'failed')),
  replaced int,
  previous_value text,
  error text,
  created_at timestamptz not null default now(),
  done_at timestamptz
);
alter table public.webflow_text_fixes enable row level security;
create index if not exists webflow_text_fixes_pending
  on public.webflow_text_fixes (id) where status = 'pending';

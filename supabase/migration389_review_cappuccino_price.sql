-- Migration 389: the cappuccino price from the "Review a space" form
-- (Jonathan, 6 Dec 2026, adding Starbucks Coffee in Victoria: "When
-- adding this space I still couldn't add the cappuccino price, which
-- was £4.45").
--
-- The form sends it as payload 'coffee_price'. When the review is
-- verified (a founder's straight away, a nomad's once checked), it goes
-- on the space the same way as a founder's save on the space's screen
-- (migration 386): tidied (35000 IDR becomes 35k IDR), and written to
-- the page by the website push. A price the owner set stays theirs.

create or replace function public.apply_review_coffee_price()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  p text;
begin
  if new.status <> 'verified' or new.venue_id is null
     or new.kind not in ('confirm', 'new_venue') then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.status = 'verified' then
    return new;
  end if;
  p := public.coffee_price_tidy(left(new.payload ->> 'coffee_price', 60));
  if p is null or char_length(p) > 40 then
    return new;
  end if;
  update public.venues v
     set coffee_price = p, coffee_price_at = now()
   where v.id = new.venue_id
     and nullif(btrim(coalesce(v.owner_content -> 'prices' ->> 'coffee', '')), '') is null;
  return new;
exception when others then
  return new;
end $$;

drop trigger if exists trg_apply_review_coffee_price on public.submissions;
create trigger trg_apply_review_coffee_price
  after insert or update of status on public.submissions
  for each row execute function public.apply_review_coffee_price();

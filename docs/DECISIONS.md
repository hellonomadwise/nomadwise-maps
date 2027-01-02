# Pending decisions — Nomad Maps

Everything built so far is live. This file tracks what is deliberately
NOT built or settled yet because it needs a decision first. Work top
to bottom when there is time. Updated 26 July 2026.

## Decisions to take together (Jonathan + Leonie)

1. **Strategy direction.** Growth engine for nomadwise, standalone
   product, or deliberate slow-down. The fresh strategy session is set
   up for this: context brief + Leonie's feedback + the plan PDF, in a
   new conversation on the most capable model. Every other joint
   decision below flows from this one.
2. **Business plan sign-off.** v1.0 is a draft. Read together, change
   what needs changing, sign v1.1. Includes the 100 euro monthly
   payout cap, the joint decision list and the weekly sync rhythm.
3. **Reverse pipeline go/no-go.** New map finds becoming staged
   nomadwise CMS drafts plus the sitemap sheet. Designed, not built.
   Touches nomadwise, so it waits for a joint yes. This is the engine
   behind 999 to 20,000 listings.
4. **Coin values sit-down.** Current reality: new space 50, confirm
   30, WiFi test 100, WiFi login 20, finder bonus 10. The review is
   right that the logic is not visible (a WiFi test pays double a full
   review). Decide the values once; changing them is now a one-line
   config edit and every screen updates, including the in-app "How
   coins work" table.
5. **Naming and logo decision**, with the capitalisation style pass
   across all UI text bundled in so the interface is touched once.
6. **List card redesign** leading with the decision facts (WiFi,
   plugs, hours, noise) and the related "Work now" ranked-list idea.
   Marked "only if continuing", so it follows the direction decision.
7. **Farming caps in code.** Per-user daily submission caps,
   per-space retest cooldowns, and the monthly payout cap enforced in
   code rather than by manual approval alone. The mechanics are clear;
   the numbers (including whether 100 euro/month stands) are the
   decision. Belongs with item 4's coin sit-down, along with the
   open question of whether surfacing a promising place (a card view
   that promotes a pin) should ever earn a reward, and if so what a
   non-farmable version looks like.
8. **After a WiFi test, return to the space page** with the new
   result showing, instead of the map. Marked "only if continuing",
   so it follows the direction decision.
9. **Pin clustering.** Needed before any bulk expansion of visible
   pins (e.g. promoting unscreened places or another import). Gated on
   those decisions, not urgent today.

## Jonathan's own list (small, mostly minutes each)

10. **Payout cap enforcement in code.** Parked on request. The plan
   promises payouts pause at 100 euro/month; making it code (about an
   hour) should happen before any wider launch if coins stay on.
11. **Gemini API key** (free, aistudio.google.com, 2 minutes) to switch
   on AI photo pre-screening, the fast fix for the stock-photo
   problem at 865-venue scale.
12. **Two-factor auth** on Google, Supabase and GitHub for both
    founders. The plan committed to this; it is the single best item
    in the whole risk register.
13. **84 unmatched listings** review sheet in Google Drive, a coffee
    session for either founder; confirmed-closed ones are also
    nomadwise cleanup candidates.
14. **Professional legal read of the terms** before the map gets big.
    The plain-language version is live and solid for beta. Updated
    1 August after the terms review: Nomadwise Ltd is now named in
    the terms, cash-out flow and menu; contributors explicitly keep
    photo ownership and grant a licence; a new account-security
    section covers hacked accounts, recovery and payouts going only
    to the account holder's own payment method.
14b. **Account management page** (change email, delete account from
    inside the app, later payment details). From the terms review;
    needed before public launch, not for beta. Sign-in is Google
    only, so there is no password to manage.
15. **Custom SMTP sender** before wider launch (sign-in emails
    currently come from the default sender).
16. **Google billing: now urgent, not October.** The trial credit is
    under 50 dollars (Google's mail, 31 July). Upgrade to a paid
    account soon: it costs nothing by itself, keeps the remaining
    credit, and unlocks the quota caps and budget alerts. Set a
    budget alert (e.g. 25 euro/month) the same day. The 31 July fix
    moved all credit-spending data jobs to one nightly run instead of
    every build, which was the main leak.

## Standing rules while these wait

Nothing public without both founders. Nothing touches nomadwise
content, data or SEO without a joint yes. Anything reversible stays
reversible.

## Shipped: the one-to-one link with nomadwise.io (12 September 2026)

Both founders agreed the first step of the Listings Engine is a
reliable link between every Nomad Maps venue and its nomadwise.io
page, in both directions, before any business features are built.

What is in place:

- The Webflow Coworking collection has a "Google Place ID" field,
  filled for 998 of 999 listings (the odd one out, Merchants Lane, is
  permanently closed: archived, with a redirect to its city page).
  The place id is the shared key on both sides; nothing else is.
- Migration 49 adds venues.webflow_slug, website_status and
  website_synced_at. The nightly job (scripts/webflow_sync.py, run by
  enrich.yml, token WEBFLOW_API_TOKEN) reads the live Webflow
  collection, matches on the place id and keeps those fields current.
  Its report lands on the sync-reports branch.
- Field ownership rule, so the two systems never fight: Webflow wins
  on words (name, type, website, instagram, neighbourhood, Google
  snapshots, fallback hours, the yes/no facts); the community wins
  on measurements (a venue's WiFi speed is never overwritten once a
  nomad has tested it there; photos and confirmations are untouched).
- The space page in the app shows "See the full guide on nomadwise.io"
  while the page is live; admins see each space's website status.
- Release control is Webflow's own per-item sitemap switch plus the
  existing nofollow field. No custom sitemap is needed.

Reverse direction (same day): founders queue a space for the site
from its page in the app ("Queue for the site", admins only; needs a
Google match). The nightly sync turns each queued space into a Webflow
DRAFT listing, attached to the matching Country, Region and Location,
with every fact the app knows and an Images entry holding the approved
community photos (Google's photos are never copied to the site). It
stays a draft until a founder adds words and pictures and publishes in
Webflow; the next night it reads as released. A space whose city or
neighbourhood matches no Webflow Location stays queued and is listed
under needs_location in the sync report. Decided: only queued spaces go
to the site, never every approved one.

Not built yet (next phases): business accounts and paid claims, the
monthly stats email, a live read of Webflow's sitemap flag (the sync
uses a snapshot from 12 September until the endpoint is confirmed).
The optional "Open in Nomad Maps" button on the website is a joint
decision.

## Shipped: the nomadwise.io control centre (13 September 2026)

An admin screen in the app ("nomadwise.io" in the menu, phone and
laptop) that works like an inbox: everything needing a decision about
the site sits in one list, each card has one or two actions, acting on
it moves it out, and an empty inbox says so. Tabs: Inbox, Drafts,
Released, Sitemap.

- Queueing no longer creates the Webflow draft straight away. The
  nightly sync PREPARES a proposal first (slug, Region, Location,
  Country, hours, facts, photo count; migration 50, venues.
  website_prepared) and the inbox shows it. The founder can change the
  slug there, the last chance before it is fixed, and taps Approve;
  the next run creates the draft and its Images entry with exactly
  that slug. Decided: no slug renames after creation, ever (they need
  redirects), so the slug is seen before it is born.
- A space whose city matches no Region lands in "Needs a Region" with
  a dropdown of the site's Regions (copied nightly into
  webflow_regions). Copenhagen is a Region, not a Location; pages may
  have a Region only.
- Every inbox card opens the full space page (tap the name) and has
  an Edit button: name, type, neighbourhood, city, links, WiFi, the
  yes/no facts and opening hours, saved straight to the venue. A
  prepared proposal stays approvable after an edit because the page
  is built from the latest details on the night it is created.
- "Not for the site" hides a space from the inbox without changing
  anything else, and records why (migration 51: a reason from a fixed
  list plus an optional note). Hidden spaces stay listed at the bottom
  of the inbox with their reason and a Bring back button, so it is
  always clear why something is on Nomad Maps but not on the site.
- Removing a space from the queue returns it to New spaces; it never
  hides it.
- Hard rule (14 Sep): no page is ever created in Webflow without a
  Country and a Region, because the slug is built from the Region and
  cannot be changed afterwards without a redirect. The app shows the
  Region and the expected slug the moment a space is queued; a queued
  space with no Region sits in "Needs a region" and cannot be prepared
  or approved until one is picked. The sync refuses to create anyway
  if either is missing (belt and braces).
- The Location (neighbourhood page) is optional and nuanced: the
  sync's match is shown as a guess and the founder confirms, changes
  or drops it before approving (migration 52, website_location_override;
  Locations copied nightly into webflow_locations).
- Sitemap tab: released pages missing from the custom sitemap become
  the exact <url> blocks to paste (priority 0.80, lastmod always dated
  yesterday with a randomised time of day), with a "mark as added"
  step.
- Opening hours written to Webflow use a plain hyphen with spaces
  ("8:00 AM - 6:00 PM"), never Google's en dash. Slugs fold accents
  (pa, not p, for "på").
- The existing Kaffebaren på Amager draft keeps its slug
  (denmark-copenhagen-kaffebaren-p-amager); the fix is for future
  spaces only.

- Slug rule (14 Sep): always country-region-name, for example
  portugal-lisbon-lacs-anjos, never the Region's own slug (some Regions
  carry the country in theirs, some do not). The country is stored on
  the venue (migration 53), prefilled from Google's address, editable
  in the control centre, and shown on every card.
- Photos before Webflow (14 Sep): a listing cannot be approved with
  fewer than three pictures. The founder pastes up to five image links
  in the control centre (the long-standing method: copy the image
  address from the place's Google page); they are stored on the venue
  (migration 54, website_photos) and the sync puts them, then any
  approved community photos, into the Images entry as the draft is
  created. The sync refuses to create with fewer than three.
- Taxonomy is the founders' (16 Sep): in the control centre the
  Region and Location are chosen from the site's own lists (copied
  nightly), never typed; what the nomad wrote and what Google says are
  shown as hints. "Needs a new Region/Location" records the wanted
  name (migration 55) and parks the space under Blocked; when the
  founder creates it in Webflow with that exact name, the sync links
  the space to it. The app never creates Regions or Locations.
- Sitemap truth (16 Sep): the nightly sync reads the live custom
  sitemap and sets or clears venues.sitemap_added_at to match, so the
  Sitemap tab only ever lists pages that really are missing, and a
  page dropped from the sitemap shows up again.
- Quick lane (14 Sep): webflow_push.yml runs the sync in --push-only
  mode every ten minutes, so a queued space has its proposal within
  minutes and an approved one its Webflow draft within minutes. The
  nightly run keeps the full pull and the Region/Location copies.
  Approving locks the slug: it is used exactly, and if it is taken the
  space comes back as Blocked (slug taken) rather than being renamed.

Still to come: moderation of business-written descriptions (a
"words waiting for review" tab in the same inbox), the live read of
Webflow's sitemap flag, and the closed-listings cleanup.

## City and area pickers on the review form (Sep 2026)

The review form shows a City field (the nomadwise.io Region the
space matched, spelled the site's way) and a Neighbourhood field
that opens a searchable list of the site's areas for that city.
Both are searchable bottom sheets, not chip rows: London alone has
dozens of areas. The nomad can pick a city page by hand when Google's
city matched nothing or matched wrongly, keep Google's city, and
type an area that is not on the site yet. Neither picker creates a
Region or Location in Webflow; unknown names reach the founders
through the inbox as before. A verified review now also sets the
venue's city (migration 56), so older "Lisboa" records become
"Lisbon" the next time a nomad reviews them.

## The site's Country beats Google's (Sep 2026)

For the slug and the inbox cards, the country comes from what the
founder typed, else the Webflow Region's Country, else Google's
address. Google says "United Kingdom" while the site files London
under England, Edinburgh under Scotland and Cardiff under Wales, so
Google's word can only be a fallback when no Region matched. Picking
a Region in Edit fills the Country field from it, and a note offers
the site's Country whenever the typed one differs.

## "No laptops" spaces in the inbox (Sep 2026)

A New space whose nomads answered "no" to laptops is almost always
not for the site. The card shows a "No laptops" chip and a note, and
its main button becomes a one-tap "Not a place to work", which files
it under Not for the site with the reason "Not really a place to
work from" and no dialog. Queueing stays possible ("Queue anyway")
because the founder, not the flag, decides.

## Published drafts are noticed within minutes (Sep 2026)

The ten-minute push run also reads the live item for every venue in
published_hidden (one small request each). A live, non-draft item
marks the venue released, so its sitemap entry appears under Sitemap
within minutes of the founder publishing in Webflow, not the next
morning. The nightly pull keeps the last word (sitemap flag,
archived, taken down). The Released chip moved to the end of the
row: it is an archive to look things up in, not a step with work.
The founder can also say "Published, add to sitemap" on a draft's
card: the venue is marked released at once and the Sitemap chip
opens, so a batch of pages can be published and added to the sitemap
in one sitting. The nightly read still corrects a page that is not
actually live.

## The database starts the push run (Sep 2026)

GitHub's ten-minute schedule turned out to run every few hours in
practice (23 runs in two days). Queue, approve and edits while queued
now nudge GitHub directly: a venues trigger (migration 57) calls the
workflow_dispatch API through pg_net, at most once every two minutes,
using a fine-grained GitHub token kept in Supabase Vault under
github_actions_token. Without the secret the trigger is a no-op and
the schedule remains the fallback. The app's promise of "within about
ten minutes" holds again, usually within two.

## Photo suggestions (Sep 2026)

The rule "Google Places photos are never copied to Webflow" is
relaxed to "never without the founder's approval". Jonathan already
copied Google's image links by hand (right-click, Copy image address);
scripts/photo_suggest.py now does the equivalent: it lists a queued
space's Google photos, resolves each to the same plain
lh3.googleusercontent.com link, adds the approved community photos,
and scores every candidate with CLIP against a written brief. The
brief says what a listing photo is for: the room, the seating, the
front, people working, a coffee with the room behind it; and what to
avoid: food and drink close-ups, pastry displays, menus, selfies,
logos. The best five go on the page's photos flagged as suggested,
the card says so, and Approve is still the founder's gate; the
photos picker shows the whole scored grid to swap any of them.
At Approve the app records what was kept and skipped; the nightly
run turns that into a taste vector (photo_taste) that nudges future
scores. Scoring runs inside GitHub Actions on open weights (no API);
Google costs are one Details and up to ten Photo media calls per
queued space, within the free tiers at current volume. If the model
cannot be loaded, Google's own photo order stands in.

## Google photos are paid for once, then free (Sep 2026)

Every Google photo the app showed went through Google's billed media
endpoint on each load (map cards, space pages, the review form), and
at 1,000 spaces a month that was the largest Google line. Now each
photo is resolved once to its plain image link and kept on the venue
(google_photo_urls, migration 59); PlacesService.photoUrl uses the
stored link whenever it has one, so a photo is billed at most once
in its life. The nightly job resolves the backlog 150 venues a night,
the review form resolves a new place's six reference photos on first
open and saves them with the venue, and the website photo suggestions
take names from the nightly snapshot instead of their own Details
call and reuse the stored links, so a queued space usually costs no
Google calls at all. Estimated at 1,000 spaces a month: about $100
instead of about $210.

## Backlog of photo links: off for now (Sep 2026)

The nightly resolving of existing venues' photo links exists to stop
paying per photo view once nomads use the app. Today the app is used
by the founders alone and the aim is listing throughput into
nomadwise.io, so it is switched off (RESOLVE_PER_NIGHT = 0) and the
free photo calls are kept for the website pipeline. The first night
already covered 150 venues. Turn it to 30 (free, slow) or 150 (about
$20, five nights) when the app gets real traffic.

## Five photos, widening the pool (Sep 2026)

The target is five usable photos per page. The snapshot holds six
Google photo names; when fewer than five of them pass the brief, the
script fetches the place's full list (up to ten, one Details call)
and scores the extra ones too. If there are still fewer than five
good ones, the five are filled with the best of the weak ones,
flagged "weak", and the card says "5 suggested, N weak (few clear
shots on Google). Check them" so the founder looks before approving.
Google's API exposes at most ten photos per place; beyond that the
founder pastes links by hand as before.

## Drafts checked and published from the app (Sep 2026)

Checking that every Webflow listing and its Images entry match was
the last step done by eye. The push run now reads each draft back:
listing and Images entry point at each other, the slug is the one
approved, Region and Country are set, the Google Place ID matches
the app, at least three photos were accepted by Webflow, nothing is
archived. The verdict (website_prepared.webflow_check) shows on the
card in In Webflow, green or with the list of problems. A clean
draft gets a "Publish on nomadwise.io" button: the run re-checks,
stages both items and publishes them live through the CMS API
(Images first), then marks the venue released so the sitemap entry
follows. "I published it in Webflow" remains for pages published by
hand. Migration 61 adds website_publish_requested_at and teaches the
nudge trigger to wake the run for it.

## Region and Location creators (Sep 2026)

The rule "the app never creates Regions or Locations in Webflow"
becomes "only from a form the founder filled in". Two creators live
in the control centre (the pin icon in the header, and the "needs a
new one" entries in Edit's pickers, pre-filled from the space). A
request (taxonomy_requests, migration 62) wakes the push run, which
builds the item the way the existing ones are built: Region = "City,
Country", label, slug country-city, Country link, category label, H2
header, optional description, map centre and zoom, turned on, logo
as OpenGraph image; Location = "Area, City", label, slug
country-city-area, Country and Region links (both fields), filter id,
category label, H2, turned on. It publishes the item, appends a new
Location to its Region's Locations list and republishes the Region,
copies the item into the app's pickers, and the spaces waiting for
it by name are linked in the same run. Countries stay Webflow-only.

## Region and Location slug conventions, verified (Sep 2026)

Checked against every item in Webflow on 18 Sep 2026. Regions: 133
of 160 live ones are country-city (england-london, denmark-copenhagen);
15 early ones (April to July 2024) are bare (lisbon, bangkok, bali);
the United States and Goa use country-state-city
(united-states-colorado-denver, india-goa-anjuna). Locations:
country-city-area throughout, including under the bare legacy
Regions (portugal-lisbon-baixa sits under the Region whose own slug
is lisbon). Apostrophes vanish rather than become hyphens
(diocletians-palace, riva-darno); slugify now does the same
everywhere. The creators pre-fill these conventions (state added
for the US and India when Google supplies it), show up to three
existing slugs from the same country or Region as examples, and let
the founder edit the slug before creating; the sync uses the slug
exactly, refusing a duplicate.

## City centre found from name and Country (Sep 2026)

The Region form used to need the map centre typed by hand, looked up
on a geocoding website with the country added so the right Lancaster
came back. The form now does that itself: once the city name and
Country are in, it asks Google for "City, Country" (one Text Search
call, inside the free monthly allowance at this volume) and fills
latitude and longitude, showing the address Google resolved so the
founder can see it is the right place. A space's own coordinates are
no longer used as the city centre. Coordinates typed by hand are
kept; "Find city centre" replaces them on purpose.

## Pickers refreshed from Webflow on demand (Sep 2026)

Ulm and its two Locations appeared in Webflow without going through
the app's creators, so the pickers, which are a copy, did not have
them until the nightly copy. Two changes: every sync run that gets
past "nothing to do" now copies the site's Regions and Locations
into the app (a few hundred rows, cheap), and the control centre's
pin menu has "Refresh Regions and Locations from Webflow", which
files a request of kind refresh (migration 63) that wakes the sync
for that copy alone. Items made in Webflow by hand are usable in the
app a minute or two later.

## Region form shows the map it will publish (Sep 2026)

Under the coordinates the form shows a live Google map at exactly
the centre and zoom the city page will use, with a pin on the
centre. It follows the fields (found, typed, or zoom edited), and
the other way round: drag or zoom the preview and "Use this view"
writes that centre and zoom into the fields. The full-page map on
the site opens two zoom levels closer, as the existing Regions do.
A handful of map loads a month, inside Google's free allowance.

## Closed places and retiring their pages (Sep 2026)

Google's business status is now recorded for every venue: the monthly
snapshot carries it at no extra cost, and a status-only check (one
cheap field, inside the free allowance) covers every page on the site
about once a month, so a closure is noticed within a month of Google
knowing. A place seen as closed for good leaves the Nomad Maps map at
once. The control centre gets a Closed section between Sitemap and
Not for the site: each card says what Google reports and when it was
first seen, with two answers. "Still open" keeps everything and asks
again only if the status changes. "Retire the page" asks the push run
to take the listing and its Images entry off the live site, archive
both, release the slug (the archived item is renamed closed-<slug>)
and add a 301 from /coworking/<slug> to the city page, recorded on
the card. Two steps stay with the founder because they touch the
whole site: removing the address from the custom sitemap and
publishing the site so the redirect goes live; the card waits for
that tick. Retired is a website status of its own and the nightly
pull leaves it alone. Migration 64.

## Food photos: a hard rule (Sep 2026)

The learned taste let a few food close-ups through. The brief now
names food close-ups separately (plates, bowls, cake slices, latte
art, display-case close-ups); a photo with 30 percent or more belief
on those is never "good" and sinks to the bottom, whatever the taste
bonus. Food is welcome only as an overview of the counter with the
shop in view, or a coffee on a table with the room behind it. The
brief carries a version number; spaces still waiting for approval are
rescored when it changes.

## Listing plans: free or Verified (Sep 2026)

The business model, decided 19 and 20 Sep: one paid tier, Verified,
99 EUR a year, annual through Stripe; Featured parked. What Verified
buys is visibility and leads, never a booking engine (the earlier
Webflow booking engine went to Stripe, took a euro a booking on day
passes, and was retired). The app is the source of truth: a Listing
plan (tier, owner, enquiry email, paid and renewal dates) lives on
the venue (migration 65) and the push run writes four Webflow fields
and republishes the page. The Coworking collection is at Webflow's
60-field limit, so the old booking-engine fields were renamed rather
than added: Premium Member is now Verified, Booking Engine is
Enquiries On, Payment Model is Listing Rank ("1"/"0", text so the
Designer can sort it), Coworking Space Email is Enquiry Email. The
Request a booking button links to Nomad Maps with the listing's slug
via a few lines of custom code (no field needed). The nightly pull
copies the Verified switch back so legacy premium pages show up in
the Paid listings section until they get a plan. Designer steps:
docs/WEBFLOW_VERIFIED_SETUP.md; page copy: docs/GET_LISTED_PAGE.md.

## Booking requests (Sep 2026)

Verified pages get a Request a booking button that opens
nomadmaps.io/?enquire=<slug>: one screen, no account, no payment
(the founders retired a real booking engine; the value is the lead).
The request is stored (migration 66, table enquiries, public insert
with a rate guard of five an hour per address and twenty per
listing, plus a honeypot in the form) and a trigger emails it through
Resend to the listing's enquiry address, copying hello@nomadwise.io,
reply-to set to the nomad. The Resend key lives in Vault as
resend_api_key; until it exists a request is kept with status failed
and the reason, the founders get the usual phone ping, and the Paid
listings card offers Re-send. The card also counts requests, which
is the number the renewal conversation is built on. PostHog gets
enquiry_opened and enquiry_sent.

## Selling Verified from the app (Sep 2026)

The Stripe payment link (product "Verified listing on nomadwise.io",
99 EUR a year) lives in the app as a constant. Every space's Listing
plan page, while the space is free, offers "Copy payment link" (the
link with the space's id as Stripe's client reference and the owner's
email pre-filled when known, so the payment attaches to the listing
on its own once the webhook exists) and "Copy offer email" (the
house-voice offer with the name, city, page and that link filled in).
New spaces and released pages both reach the plan page, so a "list
us" request is answered in three taps.

## Payments become plans by reading Stripe (Sep 2026)

No webhook endpoint: scripts/stripe_sync.py reads Stripe with a
restricted read-only key at the end of every push run and hourly, so
it lives inside the existing GitHub Actions and Supabase set-up and
needs one GitHub secret. Paid subscription checkouts are recorded in
stripe_orders (migration 67) and matched to a space by the id the
app's payment link carries, then the owner's email, then a
nomadwise.io link the buyer typed; a match sets the plan and queues
a space that is not on the site yet; no match waits at the top of
Paid listings with an Attach button (search every space by name) or
Ignore. Subscriptions are re-read each run: renewal dates refreshed,
cancelled or unpaid ones back to free. Latency is up to an hour,
which the three-working-day promise absorbs.

## Owners claim their own listing (Sep 2026)

A payment must never arrive without us knowing whose it is. Every
payment link therefore carries an id: the space's, when a founder
sends it from the control centre, or a claim's, when the owner came
on their own through nomadmaps.io/?claim. The bare link stays a
supported path but is now the exception rather than the norm, and
two Stripe custom fields (space name, nomadwise.io link) let even
that case name and often match itself.

The claim flow is three steps and has no account and no password:
find your space (the directory first, Google Maps second, which
hands us a real place id so photos, hours and rating fill themselves
in), who you are, then pay. Paying is the proof of ownership; a
password would only be a second thing to lose. The claim is written
to listing_claims (migration 68) before Stripe is reached, so an
abandoned claim is a warm lead with a phone ping rather than a lost
visitor, and nothing an unpaid stranger types ever reaches the
venues table — a brand-new space becomes a venue row only inside
claim_paid(), once the money has landed.

Details are collected after payment, not before. A long form in
front of the card loses people who would have paid; a customer who
has already paid fills one in. What the page needs on day one
(address, coordinates, hours, photos) comes from Google anyway, so
the listing is publishable without the owner typing anything.

No publication date is promised (decided with Leonie, 21 Sep 2026).
A space already on the site needs no review at all and its badge goes
on at the next push. A new one joins the publishing queue with its
Google details already filled in, and the owner is told it is in the
queue and that we email them when the page is live. Selling a
priority position is an open question, deliberately parked: it is
easier to add later than to withdraw a promise already made.

## Not yet: the private owner page

Photos, description, prices and hours from the owner are still to
build: a long secret in the address rather than a password, emailed
after payment, with submissions going through the same review as
everything else. Until then those details come by email and go in
through the control centre.

## Directory pages in the sitemap tab (Sep 2026)

The Sitemap section now covers three kinds of page, not one: the
listings (/coworking/<slug>), the region pages (/region/<slug>) and
the location pages (/locations/<slug>), each with its own chip and
count. A region or location created in Webflow and never added to the
custom sitemap earns nothing, and those pages rank for a whole city or
area, so one of them missing costs more than a missing listing does.

The mechanism is the one that already worked: webflow_regions and
webflow_locations gain sitemap_added_at (migration 69), the nightly
read of the live sitemap in webflow_sync.py marks and unmarks them,
and the tab generates the same <url> blocks to paste.

But a diff against everything that exists treats a page made two
years ago the same as one made yesterday, and the work is not
"everything ever missed", it is "these were set up recently, are
they in yet". So migration 70 turns the list into a log: every
region, location and country the sync sees for the first time from
now on is recorded with when it appeared and where it came from (the
app's creator, or made by hand in Webflow), newest first, and stays
on the list until its entry exists. Everything older is marked
untracked and never appears, so the log starts clean. Country pages
join the list for the same reason the others did.

The one-off sweep of pages quietly missed before the log began is a
separate job, deliberately not done now. When it is wanted it is one
statement per table — set sitemap_tracked = true — and the nightly
read does the rest.


## Pay first stands, against the concept's account gate (Sep 2026)

The Nomadwise For Spaces concept put account creation and an ownership
review in front of the card. Rejected, after discussion. A long form
before payment loses people who would have paid, and an ownership
queue is manual work on every single sale, which is the opposite of
reducing the founders' job to reviewing a prepared queue.

A card payment is reasonable evidence of ownership and a refund undoes
a mistake. So an unclaimed space is claimed and paid for in one go,
with no account and no review; a check is required only where a space
is already claimed or something looks wrong. Sign-in comes later, as a
way to manage an existing membership, never as a gate in front of the
card.

## Wording owners see (21 Sep, Leonie's review of the comparison)

- "Members area" is internal only. Owners see **Owner account** and
  **Manage my listing**. Reason: other platforms sell members-area
  software for a space's own customers, so the phrase misleads.
- "Written to be quoted by Google and AI assistants" was read as being
  about the description. It is about how the page is built (facts and
  structured data any search engine or assistant can read), so it now
  says **Page built to be found by Google and AI assistants**, on free
  and Verified alike.
- Order within the Verified group on a city or area page: proposed WiFi
  speed, fastest first, rating as tie-break, no reading last. Leonie to
  confirm or suggest otherwise. Position inside the group is never sold.
- Analytics for Verified: lead with actions (website clicks, map opens,
  booking requests); views only with context against nearby spaces;
  nothing public, nothing for free listings. Open whether to offer any
  analytics at all.

## Leonie's scenario questions (21 Sep): rules and build items

**Rules agreed in the answers**

- Every owner change to photos, description, prices or facts is reviewed
  before it goes live, on any tier. Owners see it as pending.
- A free claim that later upgrades is not re-reviewed: the page was
  approved at the claim; the upgrade is only the payment.
- Rejected after paying: full refund in Stripe, subscription cancelled,
  claim kept on record with the reason.
- Cancel or downgrade: Verified runs to the end of the paid year, then
  badge, placement, booking route and advert slot revert. Photos and
  description are kept unless the owner asks for removal.
- Ownership change: the listing is the fixed thing; a new owner makes a
  new claim, which goes to a person because the page is already claimed.
  Old subscription stays with the old card; the new owner starts their
  own.
- A space not on Google Maps cannot be added yet; tell them to set up a
  Google Business Profile first. A manual add form is a later option.
- Temporary closures: Google is the baseline for everyone (nightly
  refresh already marks temporarily and permanently closed).

**Build items added**

1. **Approval hold on paid claims for existing pages.** Today
   `claim_paid()` sets `listing_tier = 'verified'`, the owner details
   and the enquiry email the moment the payment lands, and the next
   push puts them on the page. A wrong or hostile claim on someone
   else's page would therefore go live until undone. Change: a paid
   claim on an existing venue lands as `status = 'paid'` with
   `needs_approval = true`; the control centre shows it as a card
   (name, claimant, email, phone, note, and whether the claimant's email
   domain matches the space's website) with Approve and Refund. Only
   Approve writes the Verified fields and the enquiry address. New
   spaces already wait in the publishing queue, so nothing changes
   there. **Built: migration 71 (`awaiting_approval`, `approve_claim`,
   `reject_claim`) and the Paid, approve? card in the control centre.**
2. **Free claim ownership check.** Confirmation sent to the email on
   the space's own website or Google listing, or a code to its public
   phone, before a free claim completes. Any claim on an already
   claimed page goes to a person.
3. **Owner status toggle: "temporarily closed until [date]".** For
   Verified owners in their account. Goes live without review, since a
   wrong "closed" only hurts the owner. Overrides Google until the date.
4. **Owner-supplied facts survive the Google refresh.** When an owner
   correction is approved, the field is marked owner-supplied and the
   nightly refresh does not overwrite it.
5. **Change log with rollback.** Every approved owner change is logged
   so a page can be put back when a nomad reports it through
   "Something need updating?".
6. **Claim page note for spaces not on Google Maps**, pointing to
   Google Business Profile.
7. **Website and Instagram on the claim form** (optional). Built:
   migration 71 and the About you step.

## Reporting out of the offer (21 Sep, Leonie)

No analytics promised to Verified for now. Raw view counts invite the
wrong comparison with social media numbers. If it comes back it is
indirect (a position such as "third most viewed space in Canggu this
month") plus things the owner already experiences (booking requests in
their inbox). Nothing public, nothing for free listings. Removed from
the comparison page, the memo, the claim screen, the offer email, the
plan page and the Get Listed copy. Verified is now five things: badge,
placement above free listings, booking requests to their inbox, their
own photos and words, their event or offer in the advert slot.

## Order within the Verified group: rotation (21 Sep, Leonie)

Any owner-supplied number (WiFi speed, ratings) can be gamed, so the
order inside the Verified group rotates nightly with the site rebuild.
Built 22 Sep: `rotate_verified()` in webflow_sync.py runs on the
nightly job, gives each Verified page a rank from "999" down,
shuffled with the date as seed, and republishes the live ones in one
call. Free stays "0"; a newly Verified page carries "1" until that
night. The Designer sort is Listing Rank Z to A, then WiFi Rating,
then Google Reviews, so free listings are ordered by WiFi (Jonathan,
22 Sep). WiFi speed stays a fact on the page, owner-reported figures
marked as such.

## Free listings: no request form (21 Sep, Leonie)

A free listing shows "Contact the space" linking straight to their
website, WhatsApp or Google Maps. No form, no auto-reply. The request
form exists only on Verified pages, where it goes to the owner's
inbox. Contact clicks on free pages are counted for the upgrade email
to the space ("43 people tried to contact you from Nomadwise last
month"). Enquiries On already switches between the two buttons.

## Google photos going blank (22 Sep)

Cause: Google photo names, and the plain image links resolved from
them, stop working about four weeks after they are issued. The
nightly job refreshed each venue's snapshot every 30 days, so venues
at the end of their cycle showed a blank photo box (Cafe Gavlen and
Original Coffee by the Lakes, synced 23 Aug; Copenhagen Coffee Lab
Santa Clara, 25 Aug), while venues refreshed more recently were fine.
Fix, three parts: the refresh cycle is 21 days; each refresh also
resolves the fresh photo names to plain links and drops links for
names Google no longer lists (`resolve_photo_links` in
enrich_venues.py); and the app heals itself, so a broken photo on a
card or the detail page fetches fresh names once for that session
and calls `report_stale_photos()` (migration 74), which puts the venue
at the front of tonight's refresh. Cost lever: `RESOLVE_AT_REFRESH`
(6 photos per venue per refresh).

## The free door on the claim page (24 September 2026)

The claim page has two doors, as planned from the start: "Claim for
free" and Verified. A free claim is the same form without payment. It
lands in Paid listings as "FREE CLAIM, APPROVE?" with the same
ownership check as a paid one. Approving records the person as the
owner on the venue (`listing_owner_name`, `listing_owner_email`); the
plan stays free and nothing visible changes on the page. A free claim
for a space not on the map creates it in the normal publishing queue.
Rejecting leaves everything untouched, nothing to refund. The recorded
owner email is what the owner account will log in with, and who the
Verified offer email goes to.

Reference for the owner account: Jonathan's concept demos of 21 Sep
(START-HERE, owner-journey, members-area). We follow them for the
free listing, ownership check by email domain or manual review, the
"My listing" editor with preview, the advert-slot message editor and
the Membership page. We deliberately differ on three points already
decided with Leonie: pay first and approve after (the demo verifies
ownership before checkout); no Performance page and no analytics; no
"nomad perks" as a separate feature (the advert slot carries an event
or offer).

## The Owner account is built (24 September 2026)

nomadmaps.io/owner, see `docs/OWNER_ACCOUNT.md`. Sign in by email
link or Google with the claim's email. My listing (description,
prices, hours, facts, photos, contact) with a live preview; Your
message (Verified only) for the advert slot; Membership. Everything
is a draft until a founder puts it on the page from the new Owner
changes tab in the control centre; Send back carries a note. The
sync writes the content to Webflow within minutes; the message rides
in the unused "Nomadwise Offers" field and the site snippet draws it
in the advert slot (Designer step pending). No analytics, no perks.

## 27 Sep 2026: the Owners tab, and proving ownership

The control-centre tab "Paid listings" is now **Owners**: everyone
who has claimed a page, free or Verified. Sections in order: waiting
for a decision (paid and free claims), payments to match, forms
started and not finished, Verified listings (paid, or made Verified
by us), free listings with an owner on record.

Every claim card checks the claimant against what Google lists for
the place: the phone number and the website. A match on either is
called strong (only the business changes those on its Google
listing). No match is "not proven yet, one WhatsApp message away", with a
button that opens WhatsApp to Google's listed number with the
question already typed (calls do not reliably reach the countries
our spaces are in; WhatsApp does). The phone number a claimant
gives is never used to guess where the space is: the country comes
from Google's address components.

## Food out of the default Google photos (28 Sep 2026)

When a space has no photos chosen for its nomadwise.io page, the app
shows Google's photos, often plates of food. The nightly run now
judges each Google photo once (`photo_suggest.py --food`, after the
snapshot refresh), with the same model and food rule as the website
photo suggestions (FOOD prompts, FOOD_HARD), and lists the food and
drink close-ups in `venues.food_photos` (migration 87). The app leaves
them out of map cards, space pages and share images; a space whose
Google photos are all food still shows them rather than a blank card.
On a space page the founder sees them dimmed and "Show this photo
again" overrules the call for good (`photos_checked` stops the job
judging it twice). No Google calls: it reads the plain links the
refresh already made. First run clears up to 500 spaces; the rest
follow over the next nights.

## Photo links made when someone looks, not for every space (28 Sep 2026)

September's Google bill (£28) was mostly photo links: the nightly
refresh paid for six photo links per space every three weeks, about
6,000 calls per round for ~1,000 spaces, and the whole catalogue was
refreshed on 22-23 Sep so every round lands at once. Google's metrics
by key showed the server key (the GitHub jobs) making ~95% of Places
calls; the app's key about 50 a day.

Now the refresh makes no photo links (enrich_venues.py
RESOLVE_AT_REFRESH = 0). The app makes a photo's link the first time
anyone sees it (PlacesService.linkFor, widgets/google_photo.dart, on
map cards, the space page and the share image), one billed call, and
saves it on the venue for every later visitor (cache_google_photos,
opened to visitors who are not signed in by migration 88, with checks
that the photo belongs to that place and the link is a Google image
link). Only photos people actually look at are paid for. The food
check covers a photo from the night after its first view; the very
first viewer of a photo may still see a food one.

## Counting Google calls by job and bill line (28 Sep 2026)

The Google bill names the kind of call (Place Details Pro, Photos...)
but not which of our jobs made it, and ~7,000 Pro calls in September
could not be traced from the code alone. Every job now counts its own
Places calls under the bill's names (scripts/google_meter.py, one
install line per script, wrapping urllib's urlopen), and so does the
app (services/google_meter.dart, an http client PlacesService uses for
every Google call). Counts land per day, job and bill line in
public.api_usage (migration 89) and show in the control centre,
Analytics, Google calls. Visitors' counts are forced to source 'app'
and capped per report. The inline-script audit workflows (run by hand)
are not counted.

Also: a discovered-place card asked Google for the same reviews twice
at once (signals and quotes); the second now waits for the first.

## Daily Google limit and phone pings (28 Sep 2026)

Google's own quotas cannot cap Places lookups per day (only per
minute), so the limit lives in our code (migration 90). Every counted
call gets Google's list price; public.google_budget() gives today's
estimated spend. At £10 a day (api_limits.places_gbp_per_day) the jobs
(scripts/google_meter.py) and the app (services/google_meter.dart)
stop calling Google until midnight UTC; free calls (photo names, IDs)
still go through. The estimate ignores Google's free allowance, so it
runs high. The phone is pinged once a day each at half the limit, at
the limit, and at 80% and 100% of the map-load cap
(api_limits.map_loads_per_day, 2,300, to match the "Map loads per
day" quota set by hand in Google Cloud). The app counts its own map
loads ("Dynamic Maps") for that.

## After the first full paid test (28 Sep 2026)

The paid path worked end to end (claim, pay with a 100% code, payment
picked up, approve, Verified, cancel, back to free). What it turned up,
fixed in migration 91 and the app:

- Owner account before approval shows the claim and where it stands
  (Claimed, Paid, Ownership check, Verified) with the account laid out
  but locked, instead of "No space on this account yet"
  (owner_pending_claims). Sign-in is pre-filled with the claim email
  (?owner&email=, or the claim made on this device), and Google gets a
  login_hint.
- Owner-facing words say what they did: "You've claimed your cafe /
  coworking space". The thank-you page says "Payment received, you're
  almost there" until we approve; it no longer says "You are Verified".
- Emails: hidden preview line (no more "nomadwiseFOR SPACES"),
  "nomadwise.io" in a sentence is not turned into a homepage link, no
  time promises, no booking button, only what is on the page. The
  page's button is "Send an enquiry" (a form that emails the space).
- Cancelling Verified emails the owner and pings the phone
  (plan_ended, called by the Stripe sync).
- Phone pings: "Someone is claiming X", the real amount and code, and
  "Owners" instead of "Paid listings".
- Owners tab: ownership line without Google's phone (Instagram or the
  website's email, never a phone call), Map and Website buttons from
  the listing, "Enquiries to", the amount paid, newest first.
- claim_paid() is no longer callable from the browser (anyone with a
  claim id could have marked it paid).

## Payments picked up the moment the owner is back (28 Sep 2026)

In the second paid test the owner, back from Stripe, saw "payment not
finished" and the phone heard minutes later: payments were only read
when the Stripe sync next ran (website push every 10 minutes, or
hourly). Now the thank-you page asks for the sync straight away
(payment_returned, migration 92: starts the "Stripe plans" workflow
for that claim, narrowly rate-limited), and the Owner account shows
"Payment confirming" with a live check while it waits, refreshing by
itself every 10 seconds until the claim moves on.

## 28 Sep 2026: "Something need updating?" moves into Nomad Maps

The link on every listing page went to a retired form. It now opens
nomadmaps.io/?update=<slug>. The page separates two people: whoever
runs the space is sent to claim it (free) and change it themselves;
visitors say what has changed (chips plus a note, when they were last
there, optional name and email). Reports go to `listing_updates`
(migration 94, admin-only reads, 5 an hour per space, 60 an hour in
all), ping the phone, and show in the control centre under Owner
changes, Suggested updates, to fix and mark done or dismiss.

## 28 Sep 2026: Leonie's owner-journey review, first round

Decided with Jonathan (28 Sep):

- **Brand.** Nomad Maps now uses Nomadwise red #FF444F (was an orange
  red, #E0442E), the site's page background #F7F7F7, and Roboto, the
  font of nomadwise.io and the logo (was Instrument Sans). App-wide,
  map included: one brand, not a separate business colour.
- **Claim step 3 is "Choose your plan":** a Free vs Verified table with
  ticks, then "Claim for free" and "Go Verified: continue to payment"
  side by side. Claiming is free; Verified is the optional upgrade.
  The side panel on steps 1 and 2 leads with "Claiming your page is
  free". No lock icon; one small line "Secure payment with Stripe".
- **Not only owners.** The claim form asks for a role (Owner, Manager,
  Marketing, Other staff, with an optional job title). Wording is "we
  check you are with the team" instead of "we confirm it is yours",
  in the app and the claim emails (migration 95). How we check: an
  email at the business's own domain matching its website (shown as
  strong in Owners), else one message to the business's own Instagram,
  WhatsApp (the number Google lists) or website email; a document
  only as a last resort, by email.
- **Phone:** country code from a searchable list (defaults to the
  space's country), number digits only, saved as "+351 912345678".
  **Instagram:** the @ is shown in front; a typed @ or a pasted
  profile link becomes the bare handle; anything else is refused.
- **Claim email vs signed-in account:** the email typed in the form
  owns the claim. Signed in as someone else, the form says so.
- **Business sign-in:** the Owner account's sign-in is titled
  "Business sign-in" (for coworking spaces and cafes), with listing
  words only. The nomads' sign-in (reviews, coins) links to it. The
  app also opens the Owner account on /owner and the claim form on
  /claim if a forwarding page is skipped.
- **Owner account:** edits autosave as a draft (3 seconds after
  typing stops, and before Go Verified leaves the page); Save draft
  and Submit for review sit in a bar at the top. The description box
  opens with the page's own description (copied from Webflow's Best
  Text by the website push, migration 96); left unchanged, the page
  keeps its formatting. The preview adds the Instagram handle, the
  map's place and the sidebar advert slot; the Your message tab shows
  where on the page the message sits. "Go Verified" buttons carry no
  price. The Verified list in Membership now names only what Verified
  adds (photos and words are free for every owner).
- **"This place was added by…"** comes off the listing template
  (Webflow Designer, by hand).

## 28 Sep 2026: the Owner account preview follows the live page

Rebuilt from screenshots of Nomio Coworking Lounge's page, in the
order a phone shows it: title ("<name> in <country> - <area>"), the
red place line with country and the Verified pill, wifi / rating /
type, one large photo and four small, the red buttons (Send an
enquiry on Verified, See Accommodation options nearby), grey tags in
the page's own words (Enough Plug Sockets, Skype Room...), the
"Something need updating?" link, the description with its section
headings, prices, the map; then the sidebar: Opening Hours, the round
link buttons (website, map, Instagram), Send an enquiry, and the
advert slot (the owner's green message card on Verified). The map is
drawn, not loaded, to keep Google calls off every redraw. Description
headings travel as "## " lines (copied from the page that way, turned
back into headings by the push); migration 97 re-copies the owned
pages' text so the headings come through.

## 29 Sep 2026: founders can preview any Owner account

To see (and improve) the member area without claiming a space, a
founder opens any listing's Owner account in preview: control centre,
Owners tab, "See any Owner account" (search by name), or "Their Owner
account" on each owner card, or nomadmaps.io/?owner&preview=<slug>.
A dark bar on top switches what the owner would see: claimed free and
not checked yet (the blurred account), paid and not checked, Free
listing, Verified. The editor shows the owner's real draft if there is
one. Nothing saves: Save draft, Submit, autosave and photos are
switched off and say so. Migration 98 (admin_owner_view, admins only).

## 29 Sep 2026: one sign-in door, two kinds of people

The nomads' sign-in led with "Review spaces. Earn coins." and the
coins-to-euros box. It now reads "Sign in to Nomadwise, which one are
you?" with two cards: "I'm looking for places to work" (this sign-in,
selected) and "I run a coworking space or cafe" (opens the Business
sign-in). The coin stats and the 100 coins = 1 EUR box are gone from
this screen; coins are mentioned once, in the first card.

## 29 Sep 2026: no long dashes in owners' words

Long dashes read as machine-written. When an owner's description or
Verified message goes on the page, the push turns any long dash (and a
spaced hyphen) into a comma: "tables—and" becomes "tables, and".
Hyphens inside words stay. Our own copy follows the same rule.

## 29 Sep 2026: prices in the right currency, and a kinder "sent back" email

Kopi Club (Kandy) submitted a cappuccino price of "2", no currency. The
Owner account now sets the currency from the space's country (Sri
Lanka: LKR, Indonesia: IDR, Portugal: EUR; from the Unicode CLDR list),
shows it beside every price box, and takes the amount only. The page
gets euro, pound and dollar with the symbol in front ("€3.60") and
every other currency with its code after ("900 LKR", "40k IDR").
"Change currency" covers spaces that price in USD. Existing prices keep
the currency written in them.

Sending changes back always emailed the owner; migration 99 rewords
it from a rejection to "a small suggestion", with the note and a
button to the Owner account, and logs a failed send in Emails to
owners.

## 29 Sep 2026: the back and forth with each owner, in one place

Each space now has a History (control centre: "History" on an owner
change card or an owner card, or from any email in Emails to owners):
claims, approval, every submission of changes (with what was
submitted), notes sent back, changes put on, visitors' suggested
updates and every email, each opening to its full text. Emails keep
their text from migration 101 on. Owners' replies arrive in the
hello@nomadwise.io inbox, not here. The space page's photos also get
left and right arrows on a computer, where a mouse cannot swipe.

## 29 Sep 2026: Owners, a user group of their own

Users -> Group now has Owner beside Customer, Friend and Team. It is
set by hand like the others, and automatically (migration 102) when an
email submits a claim, free or paid, or is the listed owner of a
space, including an owner who first signs in later. Automatic marking
only fills an empty group: it never changes Team or Friend, and moving
someone back to Customer by hand sticks unless they claim another
space.

Coins are for remote workers only. Signed in as an Owner, the app
hides the wallet, coin chips, coin wording, "How coins work", "How it
works" (two of its three pages are about coins), the Leaderboard and
"Own a space?", and the menu leads with "My Owner account". Owners are
left off the public leaderboard and out of the Customers view in
Analytics. No Cafe / Coworking / Coliving subgroups: the wording
follows the space's own type, and coliving will come as a space type.

## 29 Sep 2026: checking a resubmission in seconds

When an owner submits again after we sent their changes back, the
Owner changes card opens with "Submitted again after your note": the
note we sent, then only what they changed since, with the description
marked word by word (green is new, red was taken out) and every other
field as before → after. If they changed nothing, it says so. The
full comparison with the live page is still there, folded under
"Everything compared with the page today". It reads the sent-back
draft itself, which is never edited afterwards, so it also works for
notes sent before today (Kopi Club).

## 29 Sep 2026: WhatsApp from the control centre

Owner cards (Owners tab) and Owner changes cards now have green
WhatsApp buttons: "WhatsApp <first name>" for the person who claimed
the space (the phone from their claim form) and, when it is a
different number, "WhatsApp the space" for the number on their page.
Each opens a chat with a short hello already typed. A number typed
without its country code gets the space's country code. No button
shows when there is no number.

## 29 Sep 2026: quick questions in the Owner account

To learn what owners value and would pay for, without calls: the
Owner account shows one small card, "Help shape your Owner account",
with one question answered by tapping (or "Something else" in their
own words). At most one new question every 3 days unless the owner
asks for another; "Not now" puts a question away for 30 days. Answers
show in the control centre under Owners, "What owners tell us",
counted per answer with every own-words answer and who said what.

The first nine questions (migration 104, editable in the
owner_questions table): how people find them, what would help most,
which extras are useful, monthly or yearly, a monthly and yearly
price side by side (9 a month or 90 a year, the same money, to test
the format and not the amount), a featured spot at a randomly picked
monthly price per space (5, 9, 15, 25 or 39, the same for that space
every time) to see how the answer moves with price, marketing spend,
what a member spends with them, and who decides. Prices show in euro
for euro countries, pounds in the UK, dollars elsewhere.

## 29 Sep 2026: Free first on the claim page

Owners arrive from "List for free" on nomadwise.io, and the claim page
opened with a €99 box beside the search, which read like a bait and
switch. Steps 1 (find or add your space) now show "Two ways to be on
Nomadwise" below the search: Free first (red border, "Where every
space starts", €0 always, what it gives) and Verified beside it
("Optional", €99 a year, everything in Free plus its extras), stacked
Free first on a phone. The ordering benefit now says it plainly:
Verified spaces are always shown above free ones in their city and
area, "which counts for more as more spaces join", since a first space
in a new area (Westerwelle, Arusha) has nobody to be above yet.

## 29 Sep 2026: the description goes into More Info, the cappuccino into its own field

Jonathan's correction: More Info is the description visitors see on a
listing; Best Text is used for something else on the site. The owner's
description now goes into both. The cappuccino price goes only into
its own field (Cappuccino Price, already filled on about 410 pages),
never as a line in More Info; day, week and month passes follow the
description in More Info, one line each. When the description is
unchanged, More Info keeps the page's own text (older pages keep notes
there) minus any price lines written before. The Owner account's
description box now starts from More Info (Best Text if More Info is
empty). Kopi Club fixed by hand the same day. On the page, the
cappuccino price is best shown in the top row beside WiFi speed and
rating (Designer: copy the WiFi item, bind it to Cappuccino Price,
show it only when set).

## 29 Sep 2026: page titles never repeat the place

New pages no longer say the place twice when the space's name already
ends with it: "Westerwelle Startup Haus Arusha" in Arusha gets the
heading "Westerwelle Startup Haus in Arusha" and the title "Westerwelle
Startup Haus: Coworking Space with WiFi in Arusha". Only a trailing
place is dropped (with any comma, dash or brackets before it), never
the whole name; a name with the place elsewhere ("Arusha Coworking
Hub") keeps its name and drops the "in Arusha". The page name itself
(and its address) stays the business's full name. Westerwelle fixed
by hand the same day.

## 29 Sep 2026: Leonie's Stage 3 review of the Owner account

- S3-1 slow first load: the start screen now has a moving bar and
  "Loading places to work…", then "Almost there. The first visit takes
  a little longer…" after 6 seconds; the browser opens its connections
  (app engine, maps, fonts, database) while the page arrives. The app
  itself is downloaded once and then kept by the browser.
- S3-2/3 "We email you at": a founder's preview showed the founder's
  address; it now shows the owner's (migration 105). Real owners
  always saw their own.
- S3-5 description: no more "##". An opening text box, then sections
  the owner adds, each with a heading box and a text box. Stored the
  same way as before, so the page and the sync are unchanged.
- S3-6 currency: a dropdown you can type into, the space's own
  currency first, one for every price.
- S3-7 numbers: owners type either way; leaving the box tidies it to
  one format (1,000 and 3.60; "1.000" means a thousand, "3,6" means
  3.60, "40k" stays).
- S3-8 hours: picked, never typed: Not set, Open (from and to, every
  half hour), Closed or Open 24 hours per day, and "Use Monday's hours
  for every day". Split hours already on a page are kept as they are.
- S3-9 Instagram: the handle only, with the @ shown in the box; links
  and "@" are accepted and tidied.
- S3-10 WhatsApp: optional, with the country code picker; "leave empty
  if you do not use WhatsApp" (Jonathan: no general phone field, as the
  page has only a WhatsApp button and Webflow's field limit is full).
- S3-12 the message card uses the logo's blues (#E8F8F9, #004854)
  instead of green, in the app and in the site snippet (footer code to
  update in Webflow).
- S3-13/14 buttons on the claim page and in the Owner account: 4 px
  corners and Roboto semi-bold, as on nomadwise.io.
- S3-15 "Change membership" button, an email to hello@nomadwise.io
  with the space's name, so we can help and ask why.

## 29 Sep 2026: owners help decide what we build next

The Owner account has a fourth tab, "Build next": "Help us decide what
we build next", framed as asking for their help to make the things
that help spaces like theirs do well. Ten ideas as tap-to-vote cards
(as many as they like, tap again to take a vote back): day pass
booking, an enquiries inbox, events, offers for remote workers, a
WiFi-tested poster and badge, reviews from remote workers, memberships
sold through the page, team access, ready-made social posts, and a
featured spot in their city. Below, "Have an idea of your own?" takes
their words. Founders see the ideas ranked by votes, who voted, and
every own idea at the top of What owners tell us (migration 106).
Ideas live in the owner_ideas table, so they change without an app
update. No promise of dates: "we will let you know when one you voted
for is ready".

## 29 Sep 2026: Plan & billing, self-serve

Emailing us to change or cancel is not a good service (Jonathan). The
Owner account's Membership tab becomes "Plan & billing": the plan and
its status, the next payment, the card on file, every invoice to view
or download, Free and Verified side by side with "Switch to free"
(renewal off, Verified to the end of the paid year, optional reason)
and "Keep Verified" to undo, and Stripe's secure page for the card and
billing details, opened at the right step. Read live from Stripe from
Postgres (http extension, a restricted key in the Vault as
stripe_billing_key; docs/BILLING.md), so no webhooks or extra servers.
Switches are logged and email the team with the reason. Until the key
is in the Vault the tab shows our own records and a way to reach us.
Also: the admin menu now starts with the team's tools, in this order:
Control centre (renamed from "nomadwise.io"), Analytics, Users,
Review submissions, Feedback inbox, Sweep a city.

## 29 Sep 2026: the photo layout follows the photo count

A page's Images entry has a "Has Enough Images" switch: on shows the
big grid (one large photo, four small), off the simple slider. Older
entries had it set by hand, so Jiboia Studio (five photos) showed the
slider; fixed by hand the same day. Now every night the sync sets it
on for four or more photos and off for fewer, on every page, and
republishes those that are live. When an owner's photos are put on the
page they now also replace the page's photos (the Images entry had
not been updated before), with the switch to match. The nightly
opening-hours fill now covers every page we know, not only those the
control centre created (Jiboia's hours were empty).

## 29 Sep 2026: emails only link to a live page

The "quick note about your changes" email linked to "Your page as it
is today" even when the space had no live page yet (seen in Leonie's
test with Coastal Cowork Collective Ericeira), so the link opened
nothing. A page address can be saved before the page is live, so the
owner emails now link to a page only when it is live (the same test as
the "is live on Nomadwise" email, migration 108). Emails that had a
link line now leave it out, or say the link follows once it is live.
The "your changes are on the page" email says, for a space with no
live page yet, that the changes are approved and will be on the page
when it goes live.
Parked (Jonathan, "leave it for now"): an AI-suggested, kind note
written from what the owner entered when changes are sent back,
because a note like "these changes aren't good" is not how we want to
talk to a space. Needs a choice of AI service and a key in the Vault.

## 29 Sep 2026: Owner account on a phone

At the top of the Owner account the "See my page" link was cut off to
the right of the Verified label on a phone; it now sits on its own line
under the space's name there, and long names wrap. It also shows only
when the page is live, like the emails. Under the description, the
character count ("36 / 3,000") squeezed the "Add a section with a
heading" button; the count now sits on its own line under the text
("36 of 3,000 characters") with the button below. Price boxes no
longer take two dots or commas in a row ("1,,2", "33....3").

## 29 Sep 2026: a tighter, sharper Owner account

Jonathan found the Owner account "a bit big" and not as sharp as
Slack, Uber or Tripadvisor. The owner screens (Owner account and the
claim page) now use: 42 px buttons with 14.5 px text; boxes with
15 px text, tighter padding and 6 px corners (they had 14 px corners
next to 4 px buttons); cards with 8 px corners and 16 px padding on a
phone; headings a step lighter. On a phone the four sections are one
row of tabs with a line under the chosen one (was two rows of big
pills), prices sit two boxes to a row, and the founders' preview bar is
one slim line that swipes sideways. The page preview keeps the
website's own look.

## 30 Sep 2026: the team's own link

nomadmaps.io/admin opens the control centre straight away, without
the map and its menu (Jonathan). Signed out, it shows one "Continue
with Google" button that comes back to the same place; a non-team
account gets a polite note and the way to the map (the database still
checks every call, the link grants nothing). nomadmaps.io/?admin=analytics
and ?admin=users open those screens directly. Opened this way, the
control centre's title bar has a tools menu (Analytics, Users, Review
submissions, Feedback inbox, Open the map). The control centre's title
now reads "Control centre" (was "nomadwise.io"), like the menu.

## 30 Sep 2026: control centre and analytics upgrade

Everything from the admin wish list, built together:

- Analytics counts in the database (migration 109, admin_analytics):
  the page used to download at most 2,000 recorded actions and count
  them on the phone, which quietly undercounted once traffic grew. Same
  rules for who counts (team devices, bots and data-centre visitors that
  never act like a person are left out; Friends and Customers views).
- A 7, 30 or 90 day choice, each headline number with its change on the
  period before (green up, red down, "new").
- Where visitors come from: utm_source or ref on the link, else the site
  that sent them (recorded from today as 'referrer' on app_opened),
  grouped into Google, Instagram, nomadwise.io, WhatsApp and so on.
- The owners' funnel: claim page opened, form started, claimed free,
  went to payment, paid for Verified, with the period before.
- Searched for, little found: every Google place search now records how
  many of our spaces are within 5 km ('place_searched'); places searched
  with two or fewer show where to sweep next.
- The visitor list shows the latest 100 and loads a visitor's actions
  when opened (admin_visitor_trail).
- Control centre: a To do line on top (claims to decide, payments to
  match, owner changes, pages to approve, blocked, new spaces, pages in
  Webflow, sitemap entries, closed places), each item a tap to go there.
- Three sections, Owners, Pages and Clean-up, each with its waiting
  count, instead of eleven tabs in one row; a chosen tab now stays chosen
  when it empties, with its empty note.
- Search across everything (magnifier in the title bar): spaces by name,
  city, page address or owner email, and claims by space, owner name or
  email, each with Show in list, Open the space, Open page, Their Owner
  account, Listing plan and History.
- Send back has ready-made friendly notes to tap in and adjust (about the
  space, prices, photos, too salesy, hours, contact details, English).
- A Money card at the top of Owners: Verified, paying through Stripe,
  renewals in the next 30 days, and who switched to Free in the last 90
  days with their reason.
- A health check (heart in the title bar, green, amber or red dot): the
  last run of the nightly jobs, the website push, Stripe plans and the
  app build, read from GitHub, and today's Google spend against the
  limit.
- The title bar just says "Control centre"; the To do line replaced the
  "N to do" badge so the buttons fit on a phone.

## 30 Sep 2026: Owners on the Analytics page

The audience switch on Analytics is now Everyone, Friends, Customers and
Owners (Jonathan). Owners shows only the devices used by owner accounts
(people who run a space), so we can see how owners use the app and
their Owner account; Customers still leaves them out. Migration 110
adds p_segment 'owners' to admin_analytics; the coin economy has no
Owners view, as owners earn no coins.

## 30 Sep 2026: Google costs explained, with a limit and pauses

"What caused £1.26 today?" (Jonathan). The Google calls page now
explains each day job by job: what the job costs, its share, the calls
behind it in plain words ("99 × name, type, open or closed, photo list",
Place Details Pro) with each line's price, and what the job is for.
Earlier days open the same explanation with a tap; the month shows the
cost per job. From the same page (migration 111):
- the daily limit can be changed (£1 to £500; was a database edit);
- any job can be paused (nightly refresh, website sync, website push,
  photo suggestions, photo check, visitors in the app). A paused job
  asks Google nothing and the others carry on; the jobs read the pauses
  from google_budget() before every call (scripts/google_meter.py), the
  app likewise (GoogleMeter), where the map still works and saved
  details show instead.
The health check links to it ("What it was spent on, and pause or limit
it"). Its amber warnings for the website push and Stripe jobs now wait
3 and 8 hours: GitHub starts frequent scheduled jobs late as a matter of
course, which is not a fault.

## 1 Oct 2026: Google's free calls on the Google calls page

The Google calls page now takes Google's free monthly calls into account
(Jonathan: "where will it result in an actual £0 cost"). A card shows,
for each line of the bill, how much of this month's free allowance is
used (10,000 for Essentials lines and map loads, 5,000 for Pro, 1,000
for Enterprise and photos) and anything billed beyond it. Every day,
job and line shows its list price next to its real cost, with the free
calls used up in date order within the month, the way Google applies
them; "Free" in green where it costs nothing. The daily limit still
counts at list price, as a safety net. The allowance belongs to the
whole Google billing account (shared with anything else on it), and
Google's own billing page has the final word; we cannot read the
account itself from here.

## 1 Oct 2026: Remove an owner; the Coastal test owner removed

Leonie tested the owner journey on Coastal with a throwaway account,
and the page went through to Webflow as a draft. Jonathan wants the
draft kept (the real owner may claim it later) but not the test owner.
Migration 112 adds remove_owner(): the plan goes back to Free with no
owner, enquiry address, dates or Stripe link; the sync writes the Free
fields to the Webflow item (a draft stays a draft, nothing is
published); the owner's claims for the space are closed as abandoned
(no email); their waiting changes are dropped; the space's Stripe
orders are marked ignored so the hourly Stripe check never re-attaches
them; their account leaves the Owners group if they run no other space;
and a dated line goes into the notes. Stripe itself is not touched: a
live subscription is cancelled in Stripe by hand. The migration runs it
once for the Coastal test account and clears that account's answers,
idea votes, suggestions and billing events, so the Owners figures show
real owners only. The Listing plan page gains a "Remove owner" button
(founders only) for the next time: a test, a space that changed hands,
or a claim by the wrong person.

## 1 Oct 2026: Every enquiry reaches the space (Enquiries to pass on)

A nomad (Jan, 30 Sep) used Send an enquiry on Madeira Friends Hub, a
page we listed without the space knowing. The pop-up on free pages is a
Webflow form ("Research Form") that only emailed hello@nomadwise.io, so
the space never heard about it. Decided with Jonathan:

- The pop-up stays exactly as it is, so nomads never leave nomadwise.io
  (Jonathan's worry about continuity). The ten-minute website push now
  reads its submissions over the Webflow API (scripts/
  webflow_enquiries.py) and files them in the enquiries table next to
  the Verified form's requests. Webflow still emails hello@ as before,
  as a backup. Submissions from before this went live are kept as
  history (they count towards a space's enquiries) with nothing to do.
- Verified with an enquiry address: sent straight to the space, as
  before.
- Not claimed, or claimed on Free: the enquiry waits under Owners >
  Enquiries in the control centre, first in the To do strip, and the
  phone is pinged. The job looks for an email on the space's own
  website and suggests it. Pass on emails the space (reply-to the
  nomad, copy to hello@) with a free claim link, or for a Free owner a
  line about Verified; optionally tells the nomad it went. Already
  handled, Can't reach (optionally sends the nomad the space's website
  and Google Maps link) and Spam close it. A submission whose listing
  name is not recognised gets "Choose the space".
- Free stays "enquiries come to us first and we pass them on";
  Verified keeps "straight to your inbox".

Migration 113. The control centre shows when the pop-up was last read
and any problem, such as the Webflow token missing the "Forms: read"
permission. Since the import routes Verified pages directly, Verified
pages could use the same pop-up instead of the nomadmaps.io form.

## 1 Oct 2026: Suggested replies for Send back

Send back (owner changes) now suggests replies worked out from what the
owner entered (Jonathan: "give options when we select send back, click,
it fills a draft reply, we check the words, then send"). The checks
(widgets/reply_suggestions.dart) look for: no or a very short
description (under 25 words) or a very long one (over 350); salesy
wording ("the best", "number one", capitals, exclamation marks); a phone
number, email or link inside the description; a description not in
English; prices typed with symbols or text instead of plain numbers, and
a shorter pass costing more than a longer one; fewer than three photos;
a WhatsApp number without a country code; an Instagram entry that is not
a handle; a website box with no address or a social link; an enquiry
email that is not an email; and on Verified pages, a long or salesy
message headline. Each suggestion is a friendly, specific note; tapping
it adds it to the reply box, "Use all" puts them together, and the
general replies remain below for anything the checks cannot see. Rules,
not an AI model: free, instant, and the same words every time. Nothing
is sent until the founder presses Send back. Migration 114 lifts the
note limit from 1,000 to 2,500 characters (longer notes used to be cut
off without a word).

## 1 Oct 2026: Verified priced by region, monthly or yearly, in four currencies

Leonie's green light on the pricing framework (Notion, "Owner features
and pricing ideas"), with one change: Indonesia sits in C (Middle),
not D. Four country groups, monthly or yearly (yearly is ten months
minus one, so it ends in a 9): A 15/149, B 10/99 (the anchor, today's
price), C 6/59, D 4/39 EUR, with clean native amounts in GBP, USD and
AUD rather than a live exchange rate (see docs/BILLING.md for the
table). Currency: the UK pays in pounds only; Europe defaults to
euros, Australia to Australian dollars, everywhere else to US dollars,
each with a toggle to the others (Jonathan). One price for all space
types; monthly in every group; the price follows the space's address.
No founding-price offer: normal prices first, see how sales go
(Jonathan). The "2 months free" badge on yearly and, once a space's
day pass is known, "less than one day pass a month" are the two
persuasion lines on the page.

Built (migration 115): pricing_groups, 243 countries with their group
and default currency (editable on the new Pricing page in the control
centre, with unknown country names listed to map), pricing_for() for
the claim form and Owner account, and start_checkout(): one Stripe
Checkout session per claim in the chosen period and currency, through
the database's Stripe key, so no backend was needed. The claim form
gets a monthly/yearly switch and a currency toggle; the plan table,
the Owner account's billing tab, the control centre's offer email and
the two owner emails that quoted "99 EUR a year" now say the price for
the space's country. The hourly Stripe sync caches every price's
amounts so the page shows exactly what Stripe charges. Until the
Stripe price ids are entered, every path behaves exactly as before
(99 EUR a year through the payment link). Anon statements get 15 s
(Supabase's 3 s default would cut a slow Stripe round trip short).
The control centre's "Copy payment link" became "Copy claim link":
the claim page shows the right price and carries the owner's email.

## 2 Oct 2026: Claim form, step 2 and 3 polish

- "Where should enquiries go? (optional)" became a ticked box, "Send
  enquiries from nomads to <their email>", with the field appearing
  only when unticked (Jonathan's idea: the normal case needs no
  typing, and "optional" never had to be worked out). Unticked and
  empty is refused with a plain message.
- The Verified column of the plan table was tinted red, which reads as
  a warning; it is now the brand teal tint with the green Verified
  icon beside the name. Column sub-labels say "€0" and the chosen (or
  "from") price. The small print under the buttons is one sentence
  each: "No card needed. Nothing to pay, ever." and "Paid monthly /
  once a year through Stripe. Cancel any time."
- Prices are written with their symbol everywhere (€10, £9, A$25),
  never "10 EUR" (migration 116 for the email words).

## 3 Oct 2026: every space gets its country

The Pricing page counted 32 spaces across the four groups: most spaces
had no country recorded, so Verified would have been priced as group
B for nearly everyone. Migration 117 copies the country from the
site's Region for every space whose city is a Region, and the nightly
Google job (enrich_venues.py) fills the rest from Google's address
parts, a few hundred a night, within the free tier. A country already
on a space is never overwritten; founders can still change a space's
group on the Pricing page by country.

## 3 Oct 2026: prices live; "from €4" before a space is picked

All eight prices are in Stripe and the Pricing page shows every group
"In Stripe" (678 spaces mapped). The claim form's first step, before
a space is chosen, showed group B's "€10 a month, or €99 a year" as
if it were the one price. pricing_for() now also returns the cheapest
Verified price across the groups (migration 118), and the form says
"from €4 a month, the price depends on the country of your space"
until a space, and so a country, is known; then it shows that
country's own price in its own currency. Stripe's product description
was rewritten to the five things Verified gives (enquiries, not
"booking requests"; no analytics report).

Same day, the two plan cards under the search box (Jonathan): they
needed a scroll to see whole on a laptop, so they are shorter now
(smaller price, tighter spacing, the small print as one line under
both cards instead of a paragraph in each) and sit closer to the
search. Each card is also a choice: tapping Free or Verified selects
it, with a tick in the corner, and step three leads with the filled
button for that plan (the other stays outlined, so nothing is final).
Free is selected to start with. Tracked as claim_plan_pick.

Later the same day, step three became a pricing page (Jonathan, with
Canva and Zoom as the examples): a Monthly / Yearly switch with the
"2 months free" pill at the top and "Prices in" beside it, then Free
and Verified side by side, each with its price, its own button and
what it gives, all on one laptop screen. The tick table and the
separate "pick how to pay" box are gone. Verified wears a
"Recommended" pill; Free keeps "Where every space starts". The old
Monthly / Yearly segments were uneven (the yearly one had a second
line), which the switch avoids.

## 3 Oct 2026: a country for every space, from what the site knows

TMO Coffee Bali Kedungu Beach was priced at €10 (group B) on the
claim form: it had no country, because migration 117 only matched a
space's city to a Region, and Kedungu is a Location inside the Bali
Region. "Bali" itself was already an alias for Indonesia; the gap was
spaces with no country text at all. Migration 119 adds
venue_country_guess(), which reads the country from the page proposal
the sync prepared, the Location or Region a founder picked, the city
or neighbourhood being a Location or Region on the site, Google's
cached address parts, or the nearest Region within 30 km (the sync's
own rule; the sync now copies the Regions' coordinates for it). It
ran once for every space without a country, runs from a trigger when
a space without one is added or touched, and the sync calls
fill_venue_countries() after copying the Regions. The Pricing page
says how many spaces still have none. A country already on a space is
never changed.

## 3 Oct 2026: no "from €4" anywhere a European owner can see it

"From €4 a month" is the cheapest country's price. An owner in
Lisbon reads it, then sees €10 on the next screen and feels cheated
(Jonathan: like a UK Spotify subscriber seeing the Vietnam price). So
no figure is shown until the country is known. The Get listed page
says "Verified costs around a day pass a month" (the anchor the
prices were set by, true everywhere), and the claim form's overview
card says "Around a day pass a month, priced for your country" until
a space is picked, when it shows that country's own price. The
cheapest-price fields from migration 118 stay in the database but
nothing shows them.

Same day, the overview cards on step one lost their big price line
altogether ("Around a day pass" in a 30px numeral looked odd, as
Jonathan said a funded SaaS would never ship it). Both cards now carry
one bold sentence where the price was, at the same weight: "Free,
always" and "About the price of a day pass a month", each with a
grey line under it, and nothing says "priced for your country". The
real numbers appear on step three, once the space is known.

The Verified card's pill says "Added value" (Jonathan's wording),
not "Recommended": a recommendation from the seller is discounted on
sight (Jonathan). "Gets enquiries" was tried and dropped the same
hour, since free pages get enquiries too (passed on by us), so the
Free card now says so and the Verified line says "straight to your
inbox from the button on your page". "Above free listings" and
"Shown first in your city" were tried for the pill and set aside. The line under the two cards is a size larger and
darker, so it reads as part of the page.

One corner radius on the claim form (Jonathan): the plan cards had
16 px corners next to a 6 px search field and 4 px buttons, which
looked like two products. siteButtons() takes a radius now; the claim
form passes 16 for fields, buttons, result tiles and cards alike, and
the Owner account keeps its 4 px.

## 3 Oct 2026: back from Stripe lands on step three, not an empty form

Jonathan: "Go Verified" opens Stripe; Back or Cancel returned to an
empty step one, and step two had forgotten everything. The form now
saves a draft on this device when step three opens and again on the
way to Stripe (space, details, plan, period and currency), and on the
next visit within two hours puts the visitor straight on step three
with it all in place and a line saying nothing was charged. The
thank-you page clears the draft, so a finished claim never resumes.
A link for a different space (?claim=<other>) wins over the draft.
Step three also shows the space's name large in its own card instead
of inside a sentence, and the small print under the buttons is a size
up. The claim emails open "You've claimed your ...", not "Thanks,
you've claimed ..." (migration 120).

The one incentive to choose Verified now rather than later is
priority (Jonathan, 3 Oct; a price lock was ruled out because the
price is not going to change): step three says under the Verified
price "Verified claims are checked first, so the badge and the
enquiry button go on sooner", and under Free "A person checks your
claim in the order claims arrive", so Free still reads as a good
choice. No time is promised. The control centre's waiting list puts
paid claims first so the words are true.

## 3 Oct 2026: Outreach, a list of the spaces we talk to

For a year spaces have written to hello@ asking to be listed or to
change a page, and were told "when the members area is ready"; many
form submissions were never answered. Jonathan asked for a CRM inside
the control centre. First slice (migration 121, docs/OUTREACH.md):
space_contacts with a stage each, the messages in both directions,
reply templates filled in per contact, sending through Postmark with
guard rails (30 days between emails, 40 a day, unsubscribe on every
one), and Claimed / Verified moving by themselves from the claim form.
Website form submissions are filed by the sync. The inbox backlog (97
threads, 78 spaces, read from Gmail on 3 Oct) is imported from a file
through the app, not a migration: the site is built from the
repository via GitHub Pages, so personal details stay out of it.
Chosen with Jonathan: inbound backlog first, send from the control
centre, stages automatic where possible. Next slices: the invitation
to spaces already listed, and adding prospects from the map.

Jonathan asked to link Outreach to Spark, where the three inboxes
(hello@, jonathan@, leonie@) are read. Spark is a mail app with no way
for another program to send through it (its integrations only export
an email to a task app), so the link is "Open in mail app": the
filled-in email opens as a draft there, a founder sends it from their
own inbox, and "I sent it" records it (migration 122). That is also
the right route for invitations to spaces that never wrote to us,
which do not belong on Postmark. A fuller link (sending and reading
through the mailboxes themselves) waits on knowing who hosts them.
The outreach framework as a whole is a proposal until Leonie has
chosen between the options put to her; nothing has been sent.

Migration 121 failed on its first run: the unsubscribe token used
pgcrypto's gen_random_bytes(), which on Supabase lives in the
"extensions" schema and is not found from public. The runner applies
each file in one transaction and records it only on success, so
nothing was half-applied and the same file is retried on the next
build; it now uses the built-in gen_random_uuid(). The local test
database had pgcrypto in public, which is why the test passed; the
test database is now laid out like Supabase (pgcrypto in
"extensions"). The backlog is 78 contacts, not 79 as first reported.

## 3 Oct 2026: Outreach templates, listed spaces, spreadsheet rows

Three asks from Jonathan on first opening Outreach.
Templates can now be made, renamed and deleted as well as reworded
(migration 123); a placeholder we do not fill in is refused on saving,
so a typo is caught there and not when an email is about to go.
The spaces already on nomadwise.io come in with one button
(migration 124): they were in our database all along, so nothing is
typed or pasted. Addresses we lack are read from each space's own
website by the sync. Bringing them in sends nothing; inviting them
waits on Leonie.
The clipboard import also takes rows copied from a spreadsheet.
Reading a pasted picture was asked for and not built: the app has no
way to read an image by itself, and doing so would mean connecting a
paid reading service. For now a screenshot is turned into an import
file in a Claude session.
Also fixed: the chosen stage chip showed dark words on a dark chip,
and refusal messages from the database were cut at the first comma.

## 4 Oct 2026: "How it works" in Outreach

Jonathan asked for instructions inside Outreach. A "How it works"
button at the top opens one card with eight short sections: what it
is, the groups, the stages, getting spaces in, writing to a space,
what to do when they answer, templates, and the rules built in. The
paragraph that used to sit at the top is now one line.


## 4 Oct 2026: Page upgrades in the control centre

Jonathan asked for a place in the control centre where improvements
to coworking pages are lined up by likely impact, with buttons to ask
for more, and where nothing changes until he presses Go.
Built as Page upgrades (migrations 125 and 126,
docs/PAGE_UPGRADES.md). Each card is one change to one page with
before and after; Go sends it through the website push, Undo puts the
old text back.
Two kinds can be written to pages now. Search descriptions are built
in the database from the facts we hold (1,008 of 1,011 pages shared
one generic line), so more can be prepared at any time. Page
descriptions have to be written from each space's own website, so
"Ask for a batch" files a request and the batch is drafted in a
Claude session and uploaded; the app cannot write them by itself
without a paid writing service, which was not wanted for now. Prices
and WiFi are shown as gaps.
The queue is ordered by page views of each listing page (90 days,
from PostHog), Google reviews and type. Pages with an owner keep
their owner's description.
The nightly sync now records what each page holds
(venue_page_facts), and the sync report carries the open requests.
An independent review before shipping found that a retry after a
half-finished write could have stored the new text as the "old" one
and broken Undo, and that Take back could race the push. The push
now claims each change in the database just before writing
(upgrade_begin), which also keeps the text being replaced.

## 4 Oct 2026: Photos in Page upgrades

Counted from the Images collection: 597 of the 1,011 live pages have
fewer than five photos and 378 have one; 541 of the 597 are cafes.
Jonathan wants every page at five. Offered to have the app propose
Google photos for existing pages as it does for new ones; he chose the
manual way he already uses for new listings: open the place on Google,
copy a photo's image address, paste it into a slot.
So Page upgrades has a Photos row (migrations 127 and 128). It lists
the pages short of five, most visited first, and opens the existing
photo page with the page's current photos in the slots. Saving sends
the list to the page through the same approve, write and undo path as
the text upgrades. The nightly sync records each page's photo count
and links.
Safeguards added after review: a save is refused when the page's
photos changed after the photo page was opened; a page whose owner has
added photos in the Owner account is left out and never written over;
the push stops if the page holds a photo the founder never saw. Not
compiled or run against the live website before upload: see
`docs/PAGE_UPGRADES.md`.

## 4 Oct 2026: Search box in Clean-up

Jonathan asked for a search box on the Closed list (69 places) that
narrows the list while typing. Added to both Clean-up lists, Closed and
Not for the site. It matches every typed word against the name, area,
city, country, page address and, for hidden spaces, the reason. The
lists are already loaded, so it filters on the screen with no request;
the Temporarily and Permanently closed chips count what is left.
Same upload: the Retire dialog no longer promises a redirect. The sync
asks Webflow to add one (`POST /v2/sites/{site}/redirects`), which
Webflow documents under its Enterprise API, so on other plans it is
refused and the card shows the two addresses to add by hand. The
dialog and the retired card now say so.

## 4 Oct 2026: Two ticks on a retired card

Jonathan asked for a tick for each of his own steps after a page is
retired (the redirect, the sitemap), and for the card to go once it is
marked complete. A retired card now shows two ticks and a "Mark as
complete" button that is live only when both are ticked. The ticks are
kept in `venues.website_retire_note` as `redirect_done` and
`sitemap_done`, so they survive a reload; "Mark as complete" sets
`website_retire_done_at` as before, which takes the card off the list.
When Webflow did not take the redirect from the sync, the card gives
the old and new path with copy buttons.

## 4 Oct 2026: Candidates, the list between the map and the site

Jonathan wanted the places the nightly job finds to queue up in the
control centre for him to review and decide whether each gets a page.
The pieces existed (Sweep a city, the nightly review scan, the
"promising" pins, the pipeline from New spaces to Webflow) with one
link missing: a promising place only reached New spaces after someone
reviewed it in the app. Nothing listed the promising ones to decide on.

Candidates is that list (migration 129, `candidates_tab.dart`), the
first chip under Pages. A candidate is a discovered place that is not
a space yet, was not turned down, and either passes the map's
"promising" rule (reviews mention wifi, plugs or laptops, none warn
against working there) or is a coworking space. Best first: laptop
mentions weigh most, then plugs and wifi, coworking gets a head start,
rating and review count break ties. Worked through city by city: the
chips are the site's city pages (nearest Region within 30 km) with
candidates near them, busiest first.

Two decisions per card:
- Queue for the site: the place becomes a space, already queued
  (`candidate_queue`), and carries on through Queued, Ready to approve
  and In Webflow like any other. Nothing reaches Webflow without the
  Approve that was always needed. Google is asked once, at that tap,
  for the city and country, so the space is filed under the right city
  page from the start.
- Not for the site: off the list with a reason from the control
  centre's own list, kept in `candidate_decisions` (founders only),
  with a way back under "turned down".

Decided:
- A candidate skips New spaces and goes straight to Queued. New spaces
  is for spaces nomads verified; a founder who taps Queue on a
  candidate has made the same decision the Queue button there records.
- Candidates are not counted in To do or in the Pages number. They are
  a backlog to work through, and a standing count of hundreds would
  bury the items that are waiting on a person.
- Review quotes are shown only when asked for ("What reviews say"),
  one place at a time: each look is a paid Google call.
- The decisions live in their own table, not on `discovered_places`,
  because anyone may write to that cache.
- Not built yet, on purpose: leads scraped from other directories, and
  reading more than Google's five reviews per place. Both would feed
  this same list, so the list came first.

Also new: `.github/workflows/pr_check.yml` analyses, tests and compiles
a pull request before it is merged, with no keys and no deploy. This
change is the first delivered as a pull request instead of a zip.

Known effects, accepted:
- A queued candidate's page starts with what Google knows (hours,
  rating, photos). The work facts (WiFi speed, plugs, calls) stay
  blank until a nomad or a founder reviews the space, as on the pages
  from the 2025 import.
- On the map a queued candidate turns from a violet "promising" pin
  into a space nobody has screened yet. The nomad whose search first
  found it gets no discovery bonus for it: that bonus is paid when a
  nomad's own review of a new space is verified.

How it was checked before the merge. The database side was run against
a local copy of the schema built from every migration in this
repository: the list and its order, both decisions, the way back, a
place queued twice, and the refusal for anyone who is not a founder.
The screen was compiled by the new check and exercised by
`candidates_tab_test.dart` against stand-ins for the database and for
Google, at a phone's width (360 and 320) in the app's font. It was not
opened against live data before the merge.

## 4 Oct 2026: Undo in Outreach

Jonathan pressed "They replied" on the wrong card. A stage could
already be set back from the three dots, but that is not where anyone
looks after a slip. Now every stage change shows **Undo** in its
confirming message for eight seconds, and a Replied card has **Did not
reply**, which returns it to Contacted (New if we never wrote). App
only: the stage is a plain field, so nothing else has to be reversed.

## 4 Oct 2026: Page upgrades goes one page at a time

Jonathan on the batch buttons: he is happy with the photos flow, but
for text he does not want batches. One page at a time, with what the
page says now next to the upgrade, and the upgrade should come from
what people search for (Ahrefs), so that a listing can compete with
other directories. Anything about structure and design is to be kept
apart, because he works through that in Webflow.

What changed (migrations 129 and 130):

- "Prepare more", "Go for all shown" and "Ask for a batch" are gone,
  with the three database functions behind them.
- "Choose a page" lists the live pages, most promising first; a page
  opens with Current and Upgraded side by side for its title, search
  description and page description, each with its own Go.
- The page title is a third text part. The template's SEO title is
  the Title Tag field, so it can be changed per page.
- "Request upgrade" asks for one page; drafts are written in a Claude
  session from Ahrefs and the space's own website and uploaded with
  what each was based on. "Write my own" and, for the search
  description, "Build from the facts" work without a session.
- What a page ranks for is loaded from Ahrefs (`page_search`) and
  counts in the order of the list.
- `docs/LISTING_TEMPLATE.md` holds the structure and design items.

Found on the way: listing pages are found almost only by the place's
name ("alchemy uluwatu", 5,300 searches a month, position 7), not by
"coworking in [city]", which the region and location pages compete
for. So a listing's title and text should serve someone checking a
place they already know. The Ahrefs project has no Search Console
data connected; connecting it would give real figures per page.
Ahrefs units used for this: about 1,650 of the month's 200,000.
## 5 Oct 2026: A zip upload overwrote another session's work

The build failed after the one-page upload (commit b494171). Cause:
the zip was packaged at 04:23 UTC from main as it stood then. At
05:05 UTC the Candidates pull request was merged, adding five methods
to `app/lib/services/supabase_service.dart` and a section to this
file. At 05:32 UTC the zip was uploaded; a file uploaded on GitHub
replaces the whole file, so both additions were lost and
`candidates_tab.dart` no longer compiled. Migrations 129
(page by page) and 130 had already been applied by then, so for a
while the database was ahead of the live app.

Fixed by merging the two versions of both files (three-way, against
the commit the zip was built from). Nothing else in the Candidates
work was touched by the upload.

For every zip from now on:

- Fetch main and merge immediately before packaging, and name the
  commit the zip was built from in the message that goes with it.
- After the upload, compare every file with main again and read the
  build log; the check on pull requests does not run for an upload
  straight to main.
- New work goes into new files where it can (a new screen, a new
  service file), so two sessions seldom need the same file.
- There are two migrations numbered 129 (`129_candidates`,
  `129_page_by_page`). They are applied by file name and define
  nothing in common, so both are in place; the next free number is
  131.

## 5 Oct 2026: Team tools from both doors

Pricing, Outreach and Page upgrades could only be opened from the
team link (nomadmaps.io/admin): the Team tools button in the control
centre's top bar was hidden when the control centre was opened from
the map's menu. Jonathan asked for both ways to lead to the same
things. The button now shows either way; "Open the map" stays only
on the team link, because from the map the back arrow already leads
there.

## 5 Oct 2026: A pointing hand on Owners, Pages, Clean-up

Hovering the three tabs at the top of the control centre showed the
typing cursor. The whole page is selectable (so a name or an address
can be copied), and the tabs were plain tap areas, so their labels
counted as text. They now show a pointing hand and are left out of
text selection. The chips and buttons were already right: Material
buttons set their own cursor.

## 5 Oct 2026: WhatsApp on a claim card opens with the question typed

The WhatsApp button under a claim waiting for a decision opened an
empty chat. It now opens with Jonathan's wording, to edit or send:
"Hi, this is Jonathan from nomadwise.io. Someone called [name] has
just claimed the [space] page on our directory. Is that you, or
someone from your team? A quick yes is all we need before we hand
over the page. Thanks!" The number is the one given on the claim
form, with the country code added when it was typed without one. The
separate "WhatsApp Google's number" button (shown when ownership is
not proven) keeps its own longer message.

## 5 Oct 2026: Arrows on the city chips in Candidates

The row of city chips in Candidates scrolled sideways only by swipe,
which a mouse cannot do. It now has the same round arrows as the
group chips above it, shown only when there is more to see in that
direction. The arrows are a small widget of their own
(`app/lib/widgets/arrow_scroll_row.dart`) so any other chip row can
use them.

## 5 Oct 2026: Products in Nomad Maps, and the price check

Jonathan's rule: the bare minimum expected of us is that a price on a
listing is the price on the space's own website, so that if a space
ever asks, we can point to their site. The Webflow Products collection
held 753 products on 153 pages, 741 of them untouched since May or
August 2025 and none ever compared with a space's website.

Asked how to handle the old prices, he chose: keep them as they are,
and add a piece in the control centre to review them one space at a
time, the check done in a session against the space's website, with
his own Go for each update. The products are to feed the Owner
account later, so a space that claims its page finds them already
there to edit.

Built (migrations 131 and 132, `scripts/webflow_products.py`,
`admin_prices_screen.dart`, `products_service.dart`; full notes in
`docs/PRICE_CHECK.md`):

- `venue_products`, our copy of every product, with the day it last
  changed on the website and the day it was last checked against the
  space's site. Loaded from the Webflow export; refreshed from Webflow
  about once a day.
- Price check, in Team tools. Request a check for a space; "Copy
  requests" for the session that does it; the result comes back as
  "the same" (stamped, nothing to press), "different", "not found",
  "no longer offered" or "new". Each change shows current next to
  proposed and has its own Go, Edit, Skip and Undo. A founder can also
  correct, add or remove a product directly.
- The website push writes an approved change to Webflow within
  minutes: only the fields the change changes, republished when the
  product is live. Taking a product off archives it; a new product
  copies the page's settings from a sibling.

Decided:

- Nothing changes on a public page without a Go on that one change. A
  product found unchanged is stamped as checked without a Go, because
  that changes nothing anyone sees.
- "Not found on their website" proposes nothing. Not finding a price
  is not proof the product ended; the founder decides.
- The push claims a change before it writes. Until it reports back,
  taking the change back or editing the product again is refused. An
  independent review found that without this the page and our copy
  could part ways (Undo pressed mid-write left the new price live and
  our copy on the old one).
- A failed report back is never recorded as a failed write: the page
  has been changed by then. The next run repeats the write, which
  changes nothing more, and records it.
- Only what a change changes is written. A price update must not put
  back details that were edited by hand in Webflow in the meantime.
- Is it safe to change a price while the old booking code is still in
  the listing template? Yes. That code keeps no price of its own: the
  reservation request quotes the price on the page, and the card
  payment path works its deposit out from the same number. A correct
  price on the page is correct everywhere.
- New work went into new files (its own screen, service file, script
  and workflow step) so it does not share files with the other
  session's Candidates work. The shared files touched are
  `website_screen.dart` and `admin_gate.dart` (a menu entry each) and
  `webflow_push.yml` (one step).

Not built yet: the product list in the Owner account (next); products
for a page that has none on the website; changing which product
carries the "starting from" price (still done in Webflow).

How it was checked: the database functions on a local Postgres built
from the migrations; the script end to end against those functions
and a stand-in for Webflow (59 checks: write, undo, a failed write, a
failed report back, an interrupted run, a hand edit in Webflow, a
short read, the daily copy). Two independent reviews, one of the SQL
and Python, one of the screen; their findings are fixed. The screen
could not be compiled here and has not been opened against live data;
the first real write to Webflow will be the first Go.

## 5 Oct 2026: The first price check, four spaces

Jonathan requested 4 WALLS Coworking, ACE Coworking Space, Alt_ChiangMai
and AT 06 (migration 133).

- 4 WALLS: all ten prices match their site. Two things on their site
  that we do not show are proposed as new: a monthly subscription and
  a Monday or Friday price for the large conference room.
- Alt_ChiangMai: sixteen of eighteen match. The meeting room for 4 and
  for 8 hours is cheaper on their site than on our page (1,200 and
  2,000 THB against 1,500 and 2,500): two changes. Monitor and locker
  rental are proposed as new.
- ACE and AT 06 have no website of their own, only Instagram, which
  cannot be read for prices. Decided: their products are marked "not
  found" with a note that says exactly that, and nothing is proposed.
  A price that cannot be confirmed is not evidence that it is wrong,
  and another directory is not a source. These two need the space to
  be asked, or a look at their Instagram by a person.

Also seen on the first day: the daily copy from Webflow ran as soon as
the workflow step was in, and the screen showed 710 products on 144
pages against 753 in the export (the export's archived listings and a
few products no longer live in Webflow).

## 5 Oct 2026: the Owner account opens with the page as it is

Jonathan, looking at PLACE Coworking Phuket's Owner account after a
free claim: the preview said "No photos yet" although the page has
photos, every day's hours read "Not set" although the page shows
Google's, and he wanted to see the page as a computer shows it too.
An owner who sees their real page is more likely to work on it.

Decided and built (migration 135, `owner_screen.dart`):

- **Phone / Computer** above the page preview. Computer lays the page
  out as the site does (main column, and hours, links, enquiry button
  and advert in a column on the right), made smaller to fit the side
  panel, with "Open full size" for reading it.
- **The page's own photos.** The preview and the form's Photos section
  show the photos on the page today (the links the nightly read keeps
  in `venue_page_facts`), until the owner adds their own. Google's
  photos are the last fallback, as before.
- **"See Accommodation options nearby" is gone from the preview.** It
  is not the owner's to change and sends people away from them.
- **Tags invite more.** Under the tags the page has, two or three that
  are not ticked show faintly; tapping opens "What is true for your
  space?", every tag with one line on what it means. Same facts as the
  form's list. "Laptop Friendly" is not offered there: every listing
  is a place to work by definition and it is not one of the ten tags
  an owner's change writes to the page.
- **Hours already known are shown.** With no hours of their own, the
  form opens with the hours Google shows (what the page shows). They
  are saved as the owner's only once a day is changed, so an untouched
  page keeps following Google.
- **Passes already on the page are shown**, in the form ("On your page
  now") and in the preview's Prices, to look at. Changing them from
  the Owner account is still to build (the product list); until then
  the form says to write to hello@nomadwise.io if one is wrong, and to
  use the four price boxes only for a pass that is not listed.
- The description box now also opens with the page's text for a brand
  new owner, before the first nightly copy has run.

Not changed: what an owner can submit, and how a change is approved.

How it was checked: the database functions on a local Postgres (hours
in Google's own punctuation, a page with and without photos, products
and text, the admin gate, and that the helper cannot be called
directly). One independent review of the screen and the SQL; its eight
findings are fixed. The screen could not be compiled here.

## 5 Oct 2026: "Your page is live" for a space the owner asked for

The email told every owner the free listing was "built from public
information". Jonathan: when a manager asked us to add the space, they
gave the first details and we added to them while checking the claim.
Decided (migration 136): for a space that came from such a request (a
claim marked as a space not listed yet) the line reads "built from the
details you sent us and what we could confirm ourselves, with a button
that sends people to you. It is in your hands now." A page that was
already listed and then claimed keeps "built from public information".
Verified is unchanged.

## 5 Oct 2026: Candidates say why, and are ordered by search demand

Jonathan: "I want to know the reason why it is a candidate ... whether
Ahrefs says it has high traffic demand ... list the cafes and coworking
spaces with the highest probability of bringing us more traffic, and
generating us revenue." Until now the list was ordered only by what
Google's reviews say about working there.

Built (migration 137, `candidates_tab.dart`, `candidate.dart`), with
the other chat's agreement that Candidates was clear to change:

- **Search numbers on each card.** How often the place's name is
  searched on Google each month (Ahrefs, worldwide, looked up 5 Oct
  2026 for the 477 candidates on the list that day), with the phrase
  that was counted, so a doubtful one can be judged: `About 870
  searches a month for "the cluster"`. A number is not shown as a
  point in the place's favour when the bare name may mean something
  else, or when Google calls the place a hotel, a hostel, a library
  and the like (those searches are for a bed or a book, not for a
  place to work; the card says "but as a hostel, not a place to
  work").
- **Gap city.** A coworking space in a city where people search for
  coworking (300 or more a month) and the site lists fewer than eight
  coworking spaces says so: "People search for coworking here and we
  list no coworking spaces". The count of what we list comes from the
  nightly read of the pages, so a page published today counts from
  tomorrow.
- **The order, "Best bets first".** Ten points for each step of name
  searches (10, 30, 100, 200, 500, 1,000 a month; five when the name
  may mean something else), six for each gap
  point (5 in a city with 1,000 or more coworking searches, 3 from
  300), eight for being a coworking space (the kind that can become a
  customer), plus the review score as before. The full rule is at the
  top of migration 137.
- **"Most searched first"** is the other order: by name searches
  alone. It puts hotels and chains on top, which is why it is not the
  default.
- **The chosen city's own numbers** show above the list: searches a
  month for coworking there, how hard Ahrefs rates it (its own bands:
  easy to 10, medium to 30, hard to 70, very hard above), and what we
  list there today.
- The same places are on the list as before. Nothing joins or leaves
  it because of the numbers.

What it does not do, and why:

- **A place found after the lookup has no name searches** until the
  next lookup. The list says how many those are. It still gets its gap
  points and its review score. A new lookup is loaded with
  `set_candidate_search()` in a migration (about 11 Ahrefs units a
  place).
- **"Do other directories list it?" is not there.** That costs about
  58 Ahrefs units a place; it was looked at for 48 candidates on 5 Oct
  and is in the project's search demand note, not on the cards.
- **How hard the place's own name is to rank for is not there**
  either. The city's difficulty is.
- **"Another branch of a place we list"** (Jonathan's Openhouse
  example) was tried on the real names and left out: of 11 matches a
  simple name rule found, 4 were right. It needs a better signal than
  the name.

How it was checked: on a local Postgres loaded with the 477 real
candidates and the real page counts (the order in five cities read by
eye; every place returned once across pages in both orders; the same
477 as the old rule; a place with no numbers; bad input to the
loaders; the admin gate). The app's own tests were extended (the
wording on cards and cities, the order switch, a narrow phone) but
could not be run here; neither could the screen be compiled. One
independent review traced every test against the code by hand and
read the SQL; its findings are fixed. The app asks the old way if the
database change has not been applied, so the list cannot go blank
over this.

## 5 Oct 2026: the Money line is a funnel, and counts real money

The line read "6 Verified, 6 paying through Stripe" when all six had
been made Verified by hand and nobody had paid: it counted every
Verified listing with a "paid on" date, and the Listing plan page
fills that date in by itself. Jonathan wants it to read left to right
as a funnel that starts with the listings claimed, to count as paying
only the listings that really pay, and to show the monthly income in
euros (MRR) and the total collected.

Built (migration 138, `scripts/stripe_money.py`, `MoneyCard` in
`control_extras.dart`):

- **Left to right:** pages claimed (and the share of the live pages
  that are claimed), Verified (the share of claimed pages that are;
  when some were made Verified on a page nobody claimed, "N of them on
  a claimed page" instead), paying through Stripe (share of the
  Verified), a month (MRR), collected so far.
- **Paying** means a subscription Stripe says is running whose last
  payment was above zero. Not counted: a listing made Verified by
  hand, a 100% promotion code, a payment refunded in full, a
  subscription that ended, a subscription Stripe no longer has, a
  payment marked "ignored" under Payments. The line under the numbers
  says how many Verified listings pay nothing.
- **A payment that failed** (Stripe's "past due") still counts while
  Stripe tries the card again, and the card says how many are in that
  state. When Stripe gives up the subscription ends and drops out.
- **MRR** is each paying subscription's last payment, a yearly one
  divided by twelve.
- **Euros** come from our own price list, not an outside exchange
  rate: a plan that costs 15 EUR and 13 GBP makes a pound worth 15/13
  of a euro. Money in a currency the price list does not have is shown
  beside the euro figure in its own currency, never guessed.
- **Collected** is everything paid with refunds taken off, before
  Stripe's fees. It needs the hourly Stripe job to read each paying
  customer's payments ("Charges and Refunds: Read" on the GitHub key,
  docs/BILLING.md). Until that is allowed, each subscription's first
  payment at the checkout stands in and the card says "some first
  payments only".
- **Money no Verified listing carries** (a payment still to match, a
  listing set back to free by hand while the subscription runs) is
  counted in the euros and said in a line of its own.
- The Stripe job's new part only reads Stripe and writes one table.
  It runs after the plans are settled and can only add a warning to
  the report, so it cannot stop a payment from making a listing
  Verified. It looks about once an hour, and at once after a new
  payment or a plan that ended.

Limits, said plainly: a customer with two subscriptions has first
payments standing in for both (nothing is counted twice; this is rare
because each checkout makes its own customer). Stripe's fees are not
taken off. The euro figure is at list-price rates, so it will differ a
little from what lands in the bank.

If none of the subscriptions is found in Stripe the key is pointing at
the wrong Stripe mode (test against live): the job then records
nothing and warns, so the card keeps what it had.

How it was checked: 83 checks on a local Postgres with a made-up cast
(by hand, monthly, yearly in pounds, a free code, lapsed, refunded,
unmatched, ignored at the start and ignored later, a failed payment
being retried, a currency with no rate, an order with no currency, a
shared customer, a subscription gone from Stripe, a claimed page that
is not live) and the real script against a stand-in for Stripe, with
and without the permission to read charges, and with the wrong mode.
Two independent reviews, their findings fixed. The card could not be
compiled here and the job has not run against the real Stripe; its
first hourly run after the upload is the first real test.

## 5 Oct 2026: Candidates open on Google, and a place to stay is kept

Jonathan: a candidate's card should open the ordinary Google page for
the place, not only Google Maps (the Map button stays). And Generator
London is a hostel: neither a cafe nor a coworking space, but worth
remembering for the "best hostels / coliving in a city" pages he wants
later.

- **Google button** on each card, before Map: searches the place's
  name, with its city added when the name does not already say it
  (`Candidate.googleQuery`).
- **"A place to stay: keep for accommodation"** is a new reason under
  "Not for the site" (second in `dismissReasons`, shared with the
  spaces' own "Not for the site"). The place leaves the list as with
  any other reason; the reason is what a later accommodation shortlist
  reads (`candidate_decisions.reason`). No database change: reasons
  are free text.

## 5 Oct 2026: a brand's searches are shared, a candidate says where it is, and how sure we are of a cafe

Jonathan, looking at Candidates under "most searched first": four
cards read "WeWork - Office Space & Coworking, London", each with
"About 2,300 searches a month for wework london". "Too generic":
nothing told the four apart, and the 2,300 belong to WeWork in London,
not to one branch. Then: "Other" should ask for a reason. Then, on
Blank Street Coffee with one mention of WiFi: "I need to be more
confident a cafe on the list is a strong likelihood as a good spot to
pull out your laptop."

Built (migration 139, `enrich_venues.py`, `candidate.dart`,
`candidates_tab.dart`):

- **Shared searches.** A search phrase given to several places, and
  for a name that only counts with its city ("starbucks porto") every
  place Google shows around under that name, is the brand's. The card
  says "shared by N places with this name" in grey, and the place is
  ordered on its share (2,300 across four is 575 each) in both orders.
  "Same name" is the name before a dash, a bar or a comma, compared
  across everything the sweeps found within about 30 km, read or not.
- **Address.** `discovered_places.address` is Google's short address.
  The nightly review scan stores it from now on (same call, same
  cost), the city sweep too, and a catch-up fills it for the places
  that can be candidates, 300 a night, with an address-only call (the
  cheapest kind, about $0.005 each at list price). The card shows
  it under the city and the Google button searches the name with it.
  Until the first nightly run after the upload the cards have none.
- **How sure the reviews make us (cafes only).** Google gives five
  reviews a place. "Strong signs people work here": two or more of
  them talk about working there. "Some": one does, or plugs and WiFi
  are both mentioned. "Thin": WiFi alone or plugs alone, which any
  cafe can get. This is honest labelling of thin evidence, not new
  evidence. What would add evidence, not built, waiting for his Go:
  asking Google's own search for "laptop friendly cafe" and "cafe to
  work from" in each city and marking the places it returns (a few
  calls a city), and a session reading the web for the short list he
  is about to queue.
- **"Reviews not read yet"** no longer shows beside a count: the map
  keeps counts without the day they were read.
- **"Other"** under "Not for the site" asks for the reason and keeps
  it as the note, on Candidates and on the spaces' own dialog. Closed
  without one, nothing is turned down.

Checked: migration 139 on the 477 real candidates in a local Postgres
(the four WeWorks drop from the top to their share; a Starbucks among
six in Porto, a Regus and a Blank Street with a second branch found;
Bastard Cafe and The Cluster untouched; applying twice; paging), the
address catch-up against stand-ins for Google and the database, and
one independent review of the Dart, the tests and the nightly job.
Not compiled here.

## 5 Oct 2026: two more kinds of evidence for a candidate (Google's search, other sites)

Jonathan said yes to asking Google's own search for places to work in
each city, and added: "review competitor websites and other leading
blogs that mention cafes and coworking spaces, and then screen them to
make sure they are still open for business." He chose London first,
and laptop-cafe directories, coworking directories and city blogs and
magazines, with the list of sites shown to him.

Built (migrations 140 and 141, `scripts/place_evidence.py` called at
the end of `enrich_venues.py`, `candidate.dart`, `candidates_tab.dart`):

- **Google's search.** For each city worked on (London to start; see
  the next entry), most searched first: "laptop friendly cafe in
  <city>" and "cafe to work from in <city>", up to three pages each. Open cafes and coworking spaces within 45 km are
  kept with the phrases that returned them
  (`discovered_places.work_phrases`); a place not known yet is added,
  so this also finds candidates. Asked again after 120 days. Libraries,
  hotels and bars are left out (found places are drawn on the map).
- **Other sites.** A session reads the sites and loads the names
  (`set_mention_sources`, `set_place_mentions(city, rows)`; names, the
  neighbourhood or address a site gives, where it was read; none of
  their text). Each name is matched to a place: free first, against the
  spaces and found places we have (same name, or the name before a
  dash); then Google is asked by name, the most named first, within
  the plan of the next entry. Google's answer also says whether it is open. Outcomes:
  listed (a space on Nomad Maps), matched (a candidate), closed, not
  found, several (a brand with several places and no branch named).
  Closed, not found and several are asked again after 120 days.
- **A closed place is never a candidate**: when Google says a named
  place has closed, the found place with that id leaves the list
  whatever its reviews said.
- **On the card:** "Named by 3 sites: Thatsup, LaptopFriendly and
  Blog" and "Google returns it for ...". A place can be on the list on
  these alone. A coworking list naming a place makes it a coworking
  space on the card, whatever Google files it under.
- **The cafe grade** now counts three kinds of sign: reviews that talk
  about working there, other sites naming it, Google's search returning
  it. Strong: one kind twice over or two kinds agreeing. Some: one of
  them once, or plugs and WiFi both. Thin: WiFi or plugs alone.
- **In "best bets first":** 4 points a phrase (two at most), 3 points
  a site (a trusted one counts double, 6 at most).
- **The line under the totals** says what became of everything the
  other sites name in the chosen city.

London, read on 5 Oct 2026: 38 sites, 1,096 mentions, 845 places (492
cafes, 354 coworking spaces; 148 named by two sites or more). Weight 2
(hand-picked lists from known publishers): Thatsup, The Infatuation,
SquareMeal, London x London, The Handbook, Time Out London, Londonist,
CBRE, Work Cafes London. Left out as too loose: Cafe Nomad, Downunder
Cafe, Workfrom. Could not be read: Coworker.com, Corner, Londonyaar.
To strike a site: `update mention_sources set weight = 0 where source
= '...'`. The full list is in the project
(`growth-engine/data/2026-10-05-london-mention-sources.csv`).

Cost: see the next entry (kept inside Google's free monthly amount).
Both parts also stop at the day's Google limit and when the job is
paused in the app, and a problem saving stops the run after at most
ten calls.

Limits, said plainly. A place matched for free was open when the
sweep found it and is checked again by the 30-day review scan, not at
the moment of matching. A name can be matched to the wrong place of a
similar name; the card shows Google's name and address so it can be
seen. A brand named without a branch (Grind, WeWork) is "several" and
credits no branch. Other cities need a session to read their sites
first.

Checked (with the next entry's changes): 92 checks on a local Postgres with the 477 real candidates
and the real script against a stand-in for Google (pages, closed,
far away, a brand, a pub of the same name, a closed place of the exact
name beside an open branch, the day's limit, Google refusing, a save
that fails, the 120-day retry), both migrations applied twice, the
London load timed with 5,000 extra places (0.2 s), and one independent
review whose findings were fixed. Not compiled here, and not run
against the real Google: the first nightly run is the first real test.

## 5 Oct 2026: the evidence job stays inside Google's free amount

Jonathan, on being told the two would cost up to about $46 at list
price: "can you reduce volume down to sit within the free allowance,
minus contingency for current traffic / activity. At the moment it's
quality over quantity, and I want to make sure we iterate and get the
flow / system / process right." Nothing had been uploaded, so the
first version never ran.

Google gives each kind of call its own free amount a month (their
pricing list, checked 5 Oct 2026: Text Search Pro 5,000, Text Search
Enterprise 1,000, Place Details Essentials 10,000, Place Details
Enterprise + Atmosphere 1,000). So:

- **One kind of call, the one with the most free room.** Every call of
  the job is a Text Search asking only for name, place, type, open or
  closed and short address: "Text Search Pro". The rating would make
  it "Enterprise", so it is no longer asked for there; the review scan
  now reads the rating on a call it already makes (same price).
- **A plan the database gives each run** (`evidence_plan()`, settings
  in `sync_settings` key `place_evidence`): at most 40 calls a day and
  1,000 a month for this job; 1,500 of the 5,000 kept back for the app
  and the other jobs; and the job stops when everyone's use of the
  kind this month, read from `api_usage`, reaches 3,500. The script
  counts its own calls and cannot make more than the plan gives.
- **Quality before quantity.** London only. A named place is looked up
  only when two sites or one trusted list give it (257 of London's
  845); the 586 named by one ordinary site are parked and said so on
  the list. The search phrases are asked for London alone (6 calls).
  London needs about 260 calls in all, about a week at 40 a day.
- **Seen and stopped from the app.** The Candidates list says how many
  lookups the month has used, of the job's 1,000 and of Google's free
  5,000. The Google calls page lists the job as "Candidate evidence"
  with its own pause switch (its calls are counted apart from the
  nightly refresh: `google_meter.switch`).
- **To widen later:** `update sync_settings set value = value ||
  '{"cities": ["London", "Lisbon"]}' where key = 'place_evidence'`;
  the same for `min_points`, `calls_per_run`, `calls_per_month`,
  `keep_back`. A new city also needs its sites read and loaded.

Said to Jonathan, not acted on: the nightly review scan (250 places a
night, "Place Details Enterprise + Atmosphere") is a kind with 1,000
free a month, so at its present pace most of it is paid for at list
price. It was there before today and is his to decide.

## 5 Oct 2026: "Choose a page" is an inbox

Jonathan: "once I've reviewed and checked and pushed with a listing, I
would like it to cycle to the bottom of the list or move into a
different section, whichever you think is best. So that there is a
kind of an inbox list of todo, so it cycles, and I can just focus on
the top of the list all the time, unless I want to search."

Both (migration 142, `admin_upgrades_screen.dart`). The list runs in
three parts: pages with a draft waiting for a Go; pages not dealt with
yet, the most promising first; pages dealt with, the longest ago
first, so the list comes round again once the rest is done. A page is
dealt with when a Go or a skip was pressed on a draft for it, when an
upgrade was requested for it, or when "Done for now" was pressed on
its card. A new draft brings it back to the top by itself; "Back to
the list" does it by hand. A new chip, "Done", shows the pages dealt
with, the latest first (a requested page stays under "Requested"
instead). Search finds any page. From the first day every page that
already had a Go or a skip is "Done".

Checked: 24 checks on a local Postgres with the real pages (done, Go,
skip, requested, a new draft, back to the list, the order at the end,
nothing lost or twice), one independent review. Not compiled here.

## 5 Oct 2026: the Price check list is an inbox too

Jonathan, on the Price check list, where the four spaces already
checked sat at the top (the list ran by name): "same with this area.
For those that have been reviewed, cycle them."

Migration 143 (`admin_prices_spaces`): changes waiting for a Go first;
then the spaces not looked at yet, by name as before; then the spaces
dealt with, the longest ago first, so the stalest check is the next
one up when the rest is done. Dealt with means: looked at against
their own website, a check requested, or a Go or a skip pressed on a
change. A new change waiting for a Go brings a space back to the top.
"Checked" shows the spaces looked at, the latest first. No button was
added: here "reviewed" is a fact the check records, not a choice.

Checked: 22 checks on a local Postgres with the real products (order
of the three parts, the cycle, Checked, requested, a new change,
nothing lost or twice), applied twice. Not compiled here (the screen
only gained a sentence).

## 5 Oct 2026: an upload no longer re-runs the night's Google work

Jonathan's phone, 5 Oct: "Google lookups at half the daily limit"
three minutes after one upload, then "Google lookups paused" (the
£10 daily limit at list prices) four minutes after the next.

Cause: `enrich.yml` starts the whole nightly job whenever
`scripts/enrich_venues.py` changes on GitHub, and two of the day's
uploads changed that file (the address catch-up, then the evidence
job). Each started a full extra night's work, mainly the review scan
(250 places a run on Google's dearest kind of lookup, about £4.70 a
run at list price) and 300 address lookups. A session had said the
evidence job would start at the upload, and missed that everything
else in the file would run again too. The daily limit did its job:
nothing was asked of Google past £10, and lookups came back at
midnight UTC.

Fix (`enrich_venues.py`): a run started by a file change
(`GITHUB_EVENT_NAME` is `push`) is a test of the code. Every part asks
Google for at most 3 (coordinates, the venue refresh, the open/closed
check, the review scan, addresses, the evidence job), and a city sweep
waits for the night. The nightly schedule and the "Run workflow"
button do the full work as before.

Rule for sessions: an upload that changes `enrich_venues.py`,
`webflow_sync.py` or `photo_suggest.py` starts that workflow. Say so
before the upload, with what it will ask of Google.

Still his to decide: the review scan itself (250 a night is about
7,500 lookups a month on a kind with 1,000 free).

## 5 Oct 2026: the review scan reads 10 places a night

Jonathan, after the day's Google limit was reached: "yes make that
change. Reduce it down to 10 a night." (30 had been suggested.)

`SIGNALS_PER_RUN` is 10 (it was 250): about 300 lookups a month on a
kind of lookup with 1,000 free, where 250 a night was about 7,500. The
ten are chosen by `review_scan_due()` (migration 144): first the places
not read yet that another site names or that Google's search returns
for a place to work; then coworking spaces not read yet; then the
other unread places, the latest found first; then places read more
than 30 days ago. A place that is already a space, or was turned down
on Candidates, is left out. Google refusing a call (a quota, a key) no
longer marks the place as read.

What it costs in speed, said to him: the 4,198 found places not read
yet would take over a year at this pace, so most of them will never be
read; the ones that reach Candidates on other signs are read first. A
place read once is looked at again only when its turn comes round,
which is no longer monthly. Places found by the evidence job get their
star rating from this scan, so about ten a night.

## 5 Oct 2026: "Next up", one thing at a time

Jonathan: "Ideally I would like to get into a rhythm of opening up the
admin panel, and to have in front of me a low brain required, where I
have something in front of me, and can make a decision on that one
thing, whether it's to add photos, or review something else, or decide
whether to list it. I'm finding it a bit tricky to look in the top
right and remember the right selection, there's a few too many
different menu options at the moment."

Asked, he chose: a "Next up" card at the top of the control centre
(not a full focus screen), and "people first, then a mix".

Built (migration 145 `admin_next_up()`, `website_screen.dart`):

- **One card, above the To do line:** the next job, why, one button
  that goes straight to it, "Skip for now", and "Then: ..." naming the
  three after it.
- **Order.** People waiting on us: enquiries, claims, payments,
  suggested updates, owner changes. Then what waits for a Go: pages to
  approve, text drafts (opens that page's review), price changes
  (opens that space). Then the other jobs take turns, one each: a new
  space, a candidate, a page short of photos, a page to look at, a
  page to finish in Webflow, a closed place, a blocked page, sitemap
  entries. The turn moves on when something is decided or the screen
  opened from the card is closed.
- **Straight to the thing.** Drafts and the page to look at open that
  one page (`UpgradePageReviewScreen`); price changes open that one
  space (`PriceSpaceScreen`); photos open the list with the most
  promising page on top; the rest jump to their group in the control
  centre, and the card folds to one line so the list has the room.
  "Look at a page" also offers "Nothing to change", which marks the
  page done without opening it.
- **Nothing else moved.** The To do line, the three sections and the
  top-right menus are as they were. The card is what makes them
  unnecessary for the daily round; trimming the menus can follow once
  the card has been lived with.

Not done, and said: decisions are not yet made on the card itself
(Queue / Not for the site on a candidate, say). The card takes him to
the place where the decision is one press away. A candidate decided
right on the card would be the next step if this works for him.

Checked: `admin_next_up()` on a local Postgres with the real pages,
products and candidates (0.2 s); migration 144's order with a made-up
cast; one independent review of the Dart, whose findings were fixed
(the card waits for its reading, folds when a job is open below, shows
what was skipped, moves on when a candidate is turned down). Not
compiled here.

## 6 Oct 2026: on a laptop the menu runs down the left

Jonathan: "If possible, on desktop can we make the top right menu
items go down the left, like how you see in Supabase and GSC and a
typical members area. Also, the items like analytics and users, I
don't use as much, also pricing, review submissions, feedback inbox...
so to have them at the bottom."

Built (`website_screen.dart`, `admin_gate.dart`): from 1,000 px wide
the control centre has a menu down its left and the two menu buttons
at the top right are gone. Top: Control centre, Page upgrades, Price
check, Outreach. Middle, "Create on nomadwise.io": Country page, City
page, Area page, Refresh from Webflow. Bottom, "Less used", smaller:
Analytics, Users, Pricing, Review submissions, Feedback inbox, and
Open the map on the team link.

- A tool opened from the menu shows beside it with the menu still
  there, the tool marked. Its back arrow, and the browser's Back, lead
  to the control centre. The pages a tool opens itself (one page's
  review, one space's prices) take the whole screen as before.
- The links that go straight to a tool (`?admin=upgrades` and the
  like) now open it the same way, so the menu is there too.
- Below 1,000 px (a phone, a narrow window) nothing changed except the
  order in the "Team tools" menu: the three used every day first, the
  five seldom used below a line.

Why tools are pushed as ordinary screens and not kept in a pane with
its own navigator: the tool screens close their dialogs with the
screen's own navigator in places, and a pane navigator would have
closed the tool instead of the dialog.

Checked: one independent review of the Dart (no compile errors found;
its four findings fixed: state kept when the window crosses the width,
the tool already showing is not restarted, linked tools get the menu,
the menu is safe after sign-out). Not compiled here, and not seen on a
screen: the widths, spacing and icons are a first cut.


## 6 Oct 2026: numbers beside the left menu

Jonathan: "for each of the left hand side menu items, can you add
numbers for each, if there are open items."

Built (`website_screen.dart`, `migration146_menu_counts.sql`): a small
number sits at the right of a menu item when something is open behind
it, and nothing when nothing is. Resting the pointer on a number says
what it counts.

- Control centre: the same total as its To do line.
- Page upgrades: drafts waiting for a Go, or needing a look.
- Price check: price changes waiting for a Go, or needing a look.
- Outreach: spaces that replied, plus follow-ups that have come due
  and have not been sent (a follow-up already sent on or after its day
  is not counted; nor is a space that claimed, verified, declined,
  unsubscribed or bounced).
- Review submissions: submissions waiting, plus photos waiting.
- Feedback inbox: messages not marked done.
- Analytics, Users, Pricing and the "Create on nomadwise.io" items
  have nothing that waits, so they never show a number.

The numbers come with the "Next up" reading (`admin_next_up()` gains a
`menu` part), so there is no extra round trip. They are read again
when the control centre reloads, when "Next up" is read again, and
when the pointer comes to the menu (at most every fifteen seconds), so
a number goes down after something is dealt with inside a tool. The
phone menu has no numbers.

Checked: the database function on the test copy (counts right, applies
twice); one independent review of the Dart, its findings fixed (the
menu is safe after sign-out, the outreach count no longer includes
follow-ups already sent). Not compiled here, and not seen on a screen.

## 6 Oct 2026: Outreach shows the spaces that have claimed

Jonathan: Outreach said "Claimed 0" while three spaces had claimed
(Westerwelle Startup Haus Arusha, Place Coworking Phuket, Kopi Club).

Why it was wrong: a contact only moved to Claimed when a claim arrived
after Outreach was built, and only when the claim's address was
already a contact's address. Spaces that claimed earlier, or with an
address we did not hold, were never in the list.

Built (`migration147_outreach_claimed.sql`): the space itself now
decides, the same way the Money card counts.

- A space with an owner on record is Claimed; on the Verified plan it
  is Verified. Its line is the one with the owner's address, or the
  one for that space; when there is none, one is made ("Claimed their
  page"). Every space that already has an owner is brought in when the
  migration runs.
- It moves when the owner is put on the space (a claim approved), not
  when a claim is merely started. A claim started and dropped no
  longer shows as Claimed.
- An owner taken off a space: the line goes to Not now with a dated
  note, so nobody is written to by accident. One owner replaced by
  another: the old owner's line does the same and lets go of the space.
- The Claimed and Verified tabs count spaces, so a space with two
  lines (its own and a person who wrote to us) is one.
- The bookkeeping never stops a claim or a payment from being saved:
  if it fails it warns and steps aside.

A Verified space shows under Verified, not Claimed. The two tabs
together are the Money card's "claimed".

## 6 Oct 2026: the path through Outreach

Jonathan: "I'm wanting to visualise the steps we're taking or can take
within this outreach section, to visualise next possible steps", with
spaces that have no address, spaces that claimed and went into their
account, how often they used it, and the steps to Verified.

Built (`migration148_outreach_path.sql`, `admin_outreach_screen.dart`,
`owner_screen.dart`, `supabase_service.dart`): a card at the top of
Outreach, "The path", in two halves, each step with how many spaces
stand on it and a bar.

- Reaching them: No address yet, Ready to write to, Written to and
  waiting, Follow-up due, Replied (and "N stepped off").
- Once they have claimed: Claimed their page, Signed in to their Owner
  account, Used it, Looked at Verified, On Verified (and "N paying",
  the Money card's number).
- Tapping a step lists its spaces below and says what can be done
  next. Under a step, a red line names the spaces stuck there
  ("2 not signed in yet", "1 changed nothing"); tapping it lists them.
- A claimed space's card says what its owner did in the Owner
  account: opened how many times, changes sent, questions answered,
  ideas, billing, and whether they opened the Verified payment step.

What was not recorded until now: an owner opening their Owner account.
From this upload every opening is counted (`owner_visits`; a reload
within half an hour is the same opening; founders are not counted).
Before it, "signed in" means a sign-in with the owner's address since
their claim, and "used it" means something they saved or sent.

Meanings, so the numbers can be trusted: "Used it" is a round of
changes, a question answered, an idea voted on or suggested, or a
billing action. "Looked at Verified" is a Verified claim started for a
space they already own and not paid. The steps are not a strict
funnel: a follow-up due can also be Written to, and a space can look
at Verified without having changed anything.

Nothing here sends anything. The "next" lines are suggestions for us.

Checked: both migrations on the test copy (each case of claiming,
leaving and replacing an owner; visit counting; every step's list;
applied twice), one independent review of the SQL (its findings fixed:
the trigger cannot block a claim or payment, replaced owners, counting
spaces not lines, sign-ins counted from the claim on) and one of the
Dart (no compile errors found; wording and tap-size findings fixed).
Not compiled here, and not seen on a screen.

## 6 Oct 2026: Candidates, the strongest one at a time

Jonathan, looking at the Candidates tab on his phone (two screens of
status text, then 587 places): "How do I improve this workflow?" and
then: "If I can be given one really strong potential, based off all of
the information and the key bits of information, so I can assess
whether to say yes to it or no. Key bits of information are if it's
listed on a bunch of different listing sites, when the reviews mention
a lot of laptop use, if it's possible to work there from a laptop, and
coworking."

Built (`candidates_tab.dart`, `candidate.dart`; no database change):

- The tab opens on "Strongest, one at a time": one place in front,
  its three key facts in the same order every time (coworking space or
  cafe; how many other sites list it, and which; how many of Google's
  five reviews mention working there), then No (with the reasons),
  Later, and "Yes, queue it". After a decision the next one is there.
  "Later" puts a place at the back for this sitting only.
- A strong candidate (`Candidate.shortlisted`): it has a city page, is
  not a hotel or the like, is not one of a chain (three or more of the
  name around), and shows signs people work there. A cafe needs strong
  signs (two reviews, two sites, both of Google's phrases, or two
  kinds agreeing). A coworking space needs one review or one other
  site, or a rating of 4.3 or more from 20 or more people.
- Order (`Candidate.strength`): other sites count most, then reviews
  about working there, then coworking, then Google's own search.
- The lines about where the list comes from (sweeps, search numbers,
  other sites, Google lookups) are behind "Details". "The full list"
  is the tab as it was, with its two orders.
- Nothing new is asked of Google: review quotes are still read only
  when "What reviews say" is pressed.

How it is picked: the database already orders the list; the app reads
up to 200 at a time and keeps the strong ones, reading on until it
has 20 in hand. The card in front never changes while more arrive.

Closed places are left as they are, by his wish: each one is retired
by hand, with its redirect and its line in the sitemap done by him
(the card's own ticks and copy buttons). No "all at once" button.

Not built from the same list of ideas, to ask about later: opening on
one city (London first) with a target, and one decision for a whole
chain.

Checked: one independent review of the Dart (no compile errors found;
its findings fixed: the list can no longer ask the database for ever,
the Yes button fits a phone, the card in front stays put, a failed
read says so). Tests added for the rule and the new view. Not
compiled here, and not seen on a screen.

## 6 Oct 2026: test accounts are marked and left out of the counts

Jonathan, on "The path" saying 12 claimed: "the number of claimed
isn't correct, as a bunch of these are test accounts so were either
me or Leonie. I need to be able to mark tests so they get excluded."

Built (`migration149_outreach_tests.sql`, `admin_outreach_screen.dart`,
`supabase_service.dart`, `control_extras.dart`):

- A card's menu in Outreach has "Mark as a test" (and "Not a test" to
  undo). A test wears a TEST chip and shows under a new "Tests" chip
  and in no other tab.
- Marking a claimed space marks the owner's address: every line of
  that space and every other space claimed with the same address
  follow. Marking a line that has not claimed marks that line only.
- Tests are left out of: the chips' numbers, "The path", the number
  beside Outreach in the menu, and the Money card's "claimed" and
  "Verified". The path says how many lines were left out, and the
  Money card how many pages. Money that was really paid still counts.
- Marked by themselves, when the migration runs and from then on as a
  line arrives or an owner is put on a space: an address at
  nomadwise.io, a founder's or team member's own sign-in address (with
  or without a +tag), and a person named just "Test" or "Test Test".
- A choice made by hand is never changed back by the automatic rules.
- The mark is about the owner. When a space's owner changes or is
  taken off, the space's own lines stop being tests, so a real claim
  on a page we once tested counts.

Not done: Analytics' "owners" view and the count of Owner account
openings do not look at the mark (a test space is left out of the path
anyway).

Checked: the migration on the test copy (applied twice; hand marks,
automatic marks, a real owner following a test owner, our own form
entries), one independent review (no compile errors or failing SQL
found; its findings fixed: a mark that outlived its owner, the first
pass made quick, a hand choice holding for the whole space, the menu's
number, the Money card's shares). Not compiled here, and not seen on a
screen.

## 6 Oct 2026: the app's icon is the Nomadwise logo

Jonathan, with the red loading screen and its pin-and-laptop icon:
"I'd like to update Nomad Maps with the logo of Nomadwise." A first
version also turned the loading screen white and put the logo beside
the name in several headers. He answered: "I liked how things were
before, but just the icon to change." So only the pictures changed;
no page and no screen was touched.

The logo is the round mark from the navigation of nomadwise.io
(`nomadwise-io-logo-red.svg` in the site's Webflow assets: red sky,
two palms, clouds, waves), cut out of that vector file so every size
is sharp. The mark is a red circle, so the icon is the mark on a white
rounded tile: on the red loading screen it sits where the old icon
sat.

Pictures replaced, same names and sizes as before:

- `app/web/icons/Icon-192.png`, `Icon-512.png` (loading screen,
  iPhone home screen), `Icon-maskable-*.png` (Android home screen),
  `app/web/favicon.png` (browser tab).
- `app/web/icons/og_square.png` (shown when a link is shared): the
  icon in the middle of the red, as before.
- `app/assets/brand/app_icon.png` (in the app: welcome box, sign-in,
  install sheet, share card) and `logo_mark.png`.
- The phone apps' icon sets (`app/ios`, `app/android`), which are not
  published today, so they do not fall behind.

Not changed: the red loading screen and its words, every header, the
pins on the map. The name stays "Nomad Maps".

A home-screen icon already added to a phone keeps the old picture
until it is removed and added again; a browser tab may keep the old
one for a while.

Checked: every picture looked at after it was made, and the loading
screen drawn in a browser here with the new icon.

## 6 Oct 2026: spaces we set up ourselves are not "claimed"

Jonathan, on SOKKOOL and Neighbors and Nomads standing in Outreach as
"Claimed their page": SOKKOOL is a booking partner (terms agreed in
person, we take bookings for them) and Neighbors and Nomads paid $25
for a listing the old way. We made both Verified ourselves. "They
technically haven't claimed their profile... so they could be in that
kind of queue": the spaces to tell that their Owner account is ready.

This replaces the rule of the entry "Outreach shows the spaces that
have claimed" above ("a space with an owner on record is Claimed").

Built (`migration150_set_up_by_us.sql`, `admin_outreach_screen.dart`):

- A space is Claimed (or Verified) when a claim of its own went
  through, or its owner has opened the Owner account or done something
  in it. Every other space with an owner on record or on the Verified
  plan is "Set up by us, not claimed yet".
- Those have their own chip in Outreach ("Set up by us"), their own
  line under "The path" with its own list, and a card that says so
  ("VERIFIED BY US" or "NOT CLAIMED YET", and "Set up by us" where it
  said "Claimed their page"). They are out of Claimed, "not signed in
  yet", Verified, and the Money card's "pages claimed".
- A space leaves the group by itself when its owner claims the page or
  opens the Owner account.
- For a space with no claim on record, a sign-in by itself does not
  count as being in the Owner account: the address may have used the
  map long before we put it on the space, and there is no date to
  count from. Opening the Owner account does count (counted since
  6 Oct 2026).
- The note on the line says "Set up by us: <space>" instead of
  "Claimed <space>", for new lines and for the ones already written.
  A claim that was dropped or turned down does not make it "Claimed".

Nothing is sent to anybody by this, and no stage moves. Writing to
these spaces waits for the framework Leonie approves.

Not done: the HQ's owners card still shows the earlier count. An
owner we put on by hand who signed in before 6 Oct 2026, and did
nothing in the Owner account, reads as "no sign of them yet".

Checked: the migration on the test copy, applied twice (the two
spaces of the screenshots, an owner put on by hand with an old map
sign-in, one who opened the Owner account, a real claim with its
address put right since, a dropped claim under the same address, a
claim that adds a new space; the Money card's "claimed" equal to the
path's). Two independent reviews (no compile errors or failing SQL
found; findings fixed: the old sign-in counting as theirs, the note's
rule too loose, the Money card). Not compiled here, and not seen on a
screen.

## 6 Oct 2026: on a phone the "Next up" card steps aside

Jonathan, with a screenshot from his phone: the card and the To do
line are frozen at the top and "it blocks, uh, prevents me from being
able to do anything on the bottom side". He likes the card; it takes
too much of a small screen.

Built (`website_screen.dart`, `candidates_tab.dart`): on a screen
narrower than 700, scrolling the list down with a finger folds the
card to one line ("NEXT UP", the job, "Show") and hides the To do
line. It comes back when the list is dragged back to its top or
pulled down there, on "Show", and when another group is opened (each
group's list now starts at its top). The Candidates list does the
same. A laptop is unchanged, and a mouse wheel never folds it.

Not done: the fold is a step, not a glide with the finger. The card is
not made smaller when open.

Checked: two independent reviews acting as the compiler (no compile
errors found; findings fixed: Candidates never folding, no way back
with a mouse, a list too short to scroll folding on an iPhone). Not
compiled here, and not seen on a phone.

## 6 Oct 2026: "Coworking" and "Cafe", one way, in candidates' names

Jonathan, on the candidate "Espacio Bica Ruzafa COWORKING": where the
word is in block capitals it should read "Coworking" by default, and
"Co-working" with a dash should read "Coworking" too. Asked whether a
name wholly in capitals should be put in ordinary capitals: "Only
words like Coworking or Cafe".

Built (`migration151_tidy_coworking_names.sql`, the function
`tidy_space_name`), applied where a candidate is shown (the list,
"Next up", the ones turned down) and where one is put in the queue, so
the page that gets made carries the tidy name:

- "COWORKING", "CoWorking", and "Co-working" with a dash in any
  capitals, read "Coworking". A name typed all in small letters keeps
  its small "coworking".
- The other words for a kind of place are put right only when in
  block capitals: Cowork, Coliving, Workspace, Space, Hub, Office,
  Cafe (and Café), Coffee, Bakery, Roasters, Kitchen, Bar, Lounge,
  Studio, Hostel, Hotel. The list is in the function; a word is added
  there.
- Nothing else in a name changes: "THE HIVE COWORKING SPACE" reads
  "THE HIVE Coworking Space", "KNOCK COFFEE BAR" reads "KNOCK Coffee
  Bar". A name may be meant to be in capitals.
- Google's answer is kept as Google gave it. The map writes to that
  table as well, and the matching of names against the listing sites
  reads it, so the name is tidied on the way out instead.
- Pages already on the site, and spaces already in the queue, keep
  their names.

Checked: on the test copy with the candidates of the earlier tests:
ten names tidied, and nothing else in any row changed; a queued
candidate's page, decision and reply carry the tidy name.

## 6 Oct 2026: the coworking numbers go to the HQ once a day

Jonathan's HQ (his private page of figures, outside this app) could
not show the coworking counts by itself: they live in this database
and nothing outside can read it. He agreed to the set-up proposed:
"Yes build the daily coworking counts so the hq reads".

Built (`migration152_hq_daily_counts.sql`):

- `hq_counts()` counts what the control centre shows: candidates
  waiting, not read yet, in London, turned down, queued; every step of
  "The path" in Outreach (including "set up by us"); every number on
  the Money card; closed places still to retire; pages live (coworking
  and cafes) and spaces in the queue.
- `hq_post_counts()` posts them to PostHog as one event,
  `hq_coworking_counts`, every day at 05:15 UTC (pg_cron), and once
  when the migration runs. The HQ's refresh reads the latest one.
- Numbers only: no name, address or email leaves the database. If a
  part cannot be counted the event carries a flag for it, not the
  error's words. The PostHog key in the migration is the map's public,
  write-only key, the one the app already carries in the browser.
- The counts are the screens' own functions, so the HQ and the control
  centre cannot disagree. Those functions answer admins only, so while
  counting the job speaks as the first admin on record, and gives the
  voice back. It reads; it writes nothing but the post.

To stop it: `select cron.unschedule('hq-coworking-counts');`.

Checked: on the test copies with the real admin check in place (the
functions refuse when called as nobody, the job counts, and they
refuse again afterwards); the post's shape. Not run against the real
PostHog from here: the first event is looked for after the upload.

## 7 Oct 2026: sending from our own inbox works with Spark on Windows

Jonathan, on the Reply box in Outreach: "this open in mail app didn't
do anything. we as a business use Spark to manage our emails". His
computer runs Windows.

Why: the button fired an email link (mailto) and trusted the
computer's default mail app to be Spark. Readdle's help page says
Spark cannot be set as the default email app on Windows, so nothing
could take the link. The box then said the draft was open when it was
not.

Changed (`admin_outreach_screen.dart`, no database change): the button
is now "From my own inbox". On Windows no link is fired: the box
offers Copy the address, Copy the subject and Copy the email, to paste
into a new email in Spark, and still asks "I sent it" afterwards. On
other computers the draft opens in the mail app as before, with the
same three copy buttons and a "try again" for when nothing opened.

Not done: a one-press draft on Windows. That would need the mailboxes'
own web page (a Gmail compose link, if the mailboxes are Google's) or
sending through the mail service itself.

Checked: one independent review acting as the compiler (no compile
errors found; its findings applied). Not compiled here, and not seen
on a screen.

## 7 Oct 2026: "Next up" stands beside the list on a wide screen, and is smaller on a phone

Jonathan, with a screenshot of the control centre on his laptop and a
green ring around the empty space to the right of the list: "can this
be moved on desktop and made smaller on mobile... if it can be moved
to the side, where the green mark is, and then for the central things
to move up".

Changed (`website_screen.dart`, no database change):

- Wide screen (1,066 or more beside the menu): the card has its own
  column, 300 wide, to the right of the list. The To do line, the
  three sections and the list start at the top. What comes after the
  job is a short list under "THEN". Beside the list the card does not
  fold to one line when a job is opened: it is in nobody's way.
- In between (a narrower laptop window): as before, the card above
  the list.
- Phone: the same card, smaller. Less space around it, a smaller
  title, the explanation cut to two lines, smaller buttons ("Skip"
  for "Skip for now"), and no "Then" line. It still folds to one line
  when the list is scrolled.

Checked: one independent review acting as the compiler and reading
the layout (no errors found; its findings applied: one shape of tree
for both widths, so widening the window does not start the list
afresh). Not compiled here, and not seen on a screen: expect a round
of tweaks to sizes.

## 7 Oct 2026: the numbers beside the menu are green

Jonathan, on the left menu: "these should be green", then "the
numbers". The count badges were the red of the item you are on, which
reads as something wrong. They are green now (`website_screen.dart`);
the item you are on stays red.

## 7 Oct 2026: who looked at claiming, to follow up

Jonathan, with the phone notice "Claim page opened: Biliq Seminyak":
"a bit like a checkout cart where they got to that point, but they
didn't do anything. And then I would like to be able to reach out...
send them a message to their WhatsApp or send them an email saying,
hey, I saw that you checked out the claim page. Did you have any
questions?"

Built (`migration153_claim_lookers_and_whole_picture.sql`,
`admin_outreach_screen.dart`, `website_screen.dart`,
`supabase_service.dart`):

- The claim page already records every visit (the `claim_*` events in
  `app_events`; our own devices are left out). `claim_lookers()` reads
  them per space for the last 60 days: when last, how often, by how
  many visitors, how far they got, for how long, from where.
- A space is "to follow up" when it is unclaimed, no claim of its is
  through or waiting for us, and its claim page was opened after we
  last wrote to it and after any "Done for now".
- In Outreach: a step on the path, "Looked at the claim page"; a gold
  line on the space's card saying what happened; Reply picks the new
  follow-up template; a WhatsApp button; "Done for now". In the
  control centre: a job in "Next up" for looks of the last two weeks,
  counted in the number beside Outreach.
- A space gets its line in Outreach the moment its claim page is
  opened (the ping makes it), and the spaces of the last 60 days got
  theirs when the migration ran.
- An address typed into a claim form left unfinished is shown on the
  card, with "Use that address" when we hold none.
- WhatsApp: the box takes the number (kept on the line; "Look the
  number up on Google" asks Google once for that place), opens
  WhatsApp with the message written, and "I sent it" records it and
  moves the card to Contacted. Nothing is sent from here.
- Two templates, an email and a WhatsApp message. The visitor is not
  known to be the owner (it can be a customer or anyone), so the words
  say "if that was you". First drafts: they are changed under
  Templates.

Nothing is sent by itself, and whether these go out at all is
Jonathan's and Leonie's call, as for every outreach email.

For later (his idea the same day, with an example from another site):
an email in a sequence to owners who claimed and were approved but
have not signed in, after 7 days or a month. Not built.

Checked: the migration on the test copy, applied twice, with made-up
visits (a look and nothing more, a form begun, our own device, a
space claimed since, a claim waiting for us, written to since, "Done
for now" and a new look after it, a WhatsApp recorded, a space with
two lines, a space picked on the bare claim page, a name that is not
on the site). Two independent reviews, of the database change and of
the screens (no compile errors and nothing that would fail found;
their findings applied: one card per space, two spaces with one name,
a line only for a space on the site, the visits read quickly, the
table fitting a phone, the WhatsApp words kept out of the email
templates). Not compiled here, and not seen on a screen.

## 7 Oct 2026: the whole picture, top down, in Outreach

Jonathan: "I don't know what the 875 places with no address yet, and
87 ready to write to relate to. Is this out of how many total
spaces... I would like to see an overall top down reconciliation... a
very clear funnel or breakdown relative to the TAM kind of thing".

Why the numbers were hard to place: "The path" counts lines in
Outreach. A line is made for every unclaimed live page, and for
everyone who wrote to us, so a space can have two, and people with no
page are in it too.

Built (`admin_outreach_whole()` in the same migration, and a card
above the path): every place we know of, each counted once, top down,
in three columns (all, coworking, cafes). Found by the nightly search
and not checked; candidates; on the map only; in the queue; live. The
live ones: closed for good, or open. The open ones: claimed, set up by
us, tests, not claimed. The unclaimed by how far Outreach has got with
the space (its furthest line): replied, written to, address known, no
address, stepped off, not in Outreach yet. Then, apart, the lines for
places with no live page. Each indented group adds up to the line
above it.

Not the market: "places we know of" is what our own searches have
found in the cities we cover, not every coworking space and cafe
there is. Candidates and unchecked places are not split by kind.

Checked: on the test copy the rows add up to the number of places, and
the columns to the total.

## 7 Oct 2026: signs of interest, in one place

Jonathan, looking at the notices on his phone (a claim page opened
from a listing; "Circles House just created an account", a business
making an ordinary account on the map, which is not a claim): "I'm
just thinking about these different routes... and how we can create a
system that either captures or engages with them... within the admin
area, in a super clear way, look at these scenarios and go, right, how
do we address this?"

Built (`migration154_signs_of_interest.sql`,
`admin_outreach_screen.dart`, `website_screen.dart`,
`supabase_service.dart`):

- Outreach has three cards at the top, one showing at a time: "Signs
  of interest" (first), "The path", "The whole picture". Whatever
  step the list is showing is said in a box under them.
- "Signs of interest" is every such scenario as a row, the warmest
  first, with how many spaces stand there now, what we know, and the
  one thing to do. Before they claim: they wrote back; began the claim
  form and stopped; made an account on the map and did not claim;
  looked at the claim page; a follow-up date has come. After they
  claim: never been in their Owner account; been in and changed
  nothing; looked at Verified and did not pay; set up by us. A row
  with nobody on it stays, greyed, so the scenario is still in view.
- New: accounts on the map that are plainly a listed, unclaimed
  space's (`signup_space_matches()`, the last 120 days). It matches on
  the address on the space's own website, an address at the website's
  own domain, the space's name as the account's name (two words or
  more, so "Charlie" the person is not Charlie's the cafe), or the
  space's name as the address's domain. A public mail domain alone
  never matches. Our own accounts and people who have claimed anything
  are left out. The card says how it matched and offers "Use that
  address"; Reply picks a new template; "Done for now" sets it aside.
  A website or a name shared by more than three spaces (a chain) does
  not match, nor does a university's or a government's website.
- When a new account matches a space the phone hears of it in a notice
  of its own within the half hour (`signup_match_sync()`, which also
  makes the space's line in Outreach). The notice for the account
  itself (migration 25) is left exactly as it was, on purpose: making
  an account must never wait on the matching, and a first version that
  put the hint into that notice could have slowed a sign-up down.
- New: "began the claim form and stopped" as its own row (the spaces
  among those who looked at the claim page whose form has an address
  typed into it). They already get one reminder by itself the next
  morning (`nudge_started_claims`, since migration 81).
- "Next up" has a job for such accounts of the last two weeks, and
  they count in the number beside Outreach.

Nothing is sent by itself. Writing to an address someone gave to make
an account, about their own space's page, is Jonathan's and Leonie's
call each time.

Not built: the reminder that goes by itself to owners who claimed and
never came in (his idea of the same day).

Checked: the migration on the test copy with made-up accounts (the
space's name on a public mail address, a one-word name that is also a
person's, the website's own domain, the address on the website, a
claimed space, a space with a claim waiting, an account older than the
window, a "website" that is a social profile, a university's website,
a chain of four, our own test address, a new account bringing its
notice once and not twice), and with a thousand spaces and two
thousand accounts (the matching takes well under a tenth of a second).
Not compiled here, and not seen on a screen.

## 7 Oct 2026: where a claim page visitor was (migration 154)

Jonathan, on the "Claim page opened" notices: "if they are in Chiang
Mai and looking in Chiang Mai, it's most likely... the actual owner.
Whereas if someone in Canada is looking at Yellow Coworking, then it's
less likely. It doesn't always be the case... I would like the
information to take account of that." And: "it's also plausible that
the user could be using a VPN, so it's never totally accurate."

- The claim page tells `claim_opened()` roughly where the visitor is:
  the country and town of the internet connection (the same lookup the
  app already makes once per visit to tell data centres apart), and
  the time zone the device's clock is set to. A VPN moves the first
  and not the second, so the two together say more than either. No
  address, and no position beyond the nearest tenth of a degree, which
  is used to measure the distance and then dropped.
- It is judged against the space (`claim_geo_judge`): "near" (the
  connection is within 60 km, or in a town the space's address names),
  "country" (the connection, or failing that the clock, is in the
  space's country), "far" (another country), or not known.
- The phone notice says it, in its title too ("Claim page opened, from
  nearby", "same country", "from abroad"), and says when the
  connection is a VPN or a data centre, and when the clock tells
  another story than the connection.
- It is kept per visit (`claim_visit_geo`: country, town, distance,
  clock's country; our own devices are left out when read, and a
  device marked internal keeps nothing). The look's card in Outreach
  shows the nearest of the visits of the two weeks up to the latest
  one, and the nearer looks come first in the list. "Next up" names
  the nearest one first. "Signs of interest" says how many of the
  looks were from the space's own area or country.
- The visits since 28 Sep were filled in from the analytics
  (connection only), so the looks already listed say where they were
  from. The ones from Denmark, which are ours, were left out.
- An app from before this (four things sent, not five) still works,
  and the server falls back to the country it saw itself.

It is a hint, never proof, and every sentence it writes says "likely"
or "less likely". Singapore in particular stands for a lot of South
East Asian traffic.

Also in this migration, from the checks of the Signs of interest
screen: the number beside Outreach counts a space once when it both
looked and made an account; the matching was rewritten so it does not
compare every account with every space; a template that is missing
falls back in turn (account, look, plain reply).

Not built: a place for a visit that began without a space (the claim
page opened from "List my space", the space picked on the page). The
notice says where the visitor was; the look's card does not.

Checked: on the test copy with made-up visits (near by distance, near
by town name, a VPN in Singapore with the clock on Bali time, another
country, same country with the clock elsewhere, only the clock known,
a data centre, no place at all, an old app, rubbish sent in, our own
device). Not compiled here, and not seen on a screen. Not checked: that
Supabase passes the country it saw (`cf-ipcountry`); if it does not,
the only loss is the fallback for old apps.

## 7 Oct 2026: a Location only when it is almost certain, and the map (migration 155)

Jonathan, on the review card of a space (Terra Cafe, Munich): "I want
to make a system on how to assign a location... it should consider
the existing locations within nomadwise, and go about a systematic
way of assigning a new one, but only if it's almost certain. It
should be something that most people would consider it to be. It also
varies depending on whether it's a city, or island, or rural
location." His words for the levels: Country, Region, Location ("the
City word isn't exactly accurate... Bali is a region and Uluwatu is a
Location"). And: "I would like to see potential other spaces nearby on
a map, because if a previous space has been assigned a location, it
makes it easier to decide... (but not always)."

- Before: the website sync gave a space the first Location whose name
  matched any of its area names, anywhere in the world, and the card
  called it "guessed, check it". Kuta on Lombok could be filed under
  Kuta on Bali.
- Now two signs are read: the area's name is a Location of the
  space's own Region; and the nearest listed places of that Region
  agree on one (two or more, and two in three, of the six nearest
  within reach). Both and the same: assigned. One, or two that
  disagree: a suggestion with "Use it". Neither: none. `docs/LOCATIONS.md`
  has the table.
- Reach by kind of Region: city 1.5 km, island 4 km, rural or wide
  area 8 km (`webflow_regions.kind`, seeded by name, changed from the
  map).
- A Location's name points to a Region only when the space can be in
  it (within 80 km of the Region's centre, or the Region's name among
  the space's area names).
- The verdict is made in the database (`location_verdict`), called by
  the sync and by the app's map, so both say the same.
- The map (`NearbySpacesScreen`): listed places around the space as
  dots coloured by Location, the verdict above, the Locations to tap
  below. Opened from the card ("Nearby spaces on a map", and a NEARBY
  cell beside Country, Region, Location).
- The sync now keeps each listed place's Region and Location ids on
  the venue, and Google's names for a queued space's area (`g_area`),
  asked once per space where it was asked on every ten-minute run.
- A space already approved keeps the Location it was approved with.
- If the sync runs before the migration is applied (an upload starts
  both), it carries on as before, only with the Region check.

A stricter rule means fewer Locations given by themselves and more
suggestions for him to take with one tap. That is the point: "only if
it's almost certain".

Not built: proposing a new Location at five places sharing an area
name (his answer: 5 places); the area names of live pages without a
Location are not collected yet, and collecting them asks Google once
per page, which is his call.

Checked: the migration on the test copy (made-up places in Munich,
Bali and Lombok: both signs, one, two that disagree, none, one
neighbour only, island reach, a space with no Region, the kind
changed, applied twice); the sync's new steps run by themselves
against made-up Regions and Locations (Kuta on Lombok, a founder's
choices, an approved space, the database not ready). The sync as a
whole was not run here, the app was not compiled, and the map was not
seen on a screen.

## 7 Oct 2026: the old booking engine's fields are left alone on a free page

Found while setting Workspace 6's booking email (now
jon@twotoneams.nl, changed in Webflow by hand with Jonathan's Go after
a real booking came through the old engine that morning).

Three Webflow fields have two meanings. For the Verified system they
are "Enquiries On" (`booking-engine`), "Listing Rank" (`booking-model`,
1 or 0) and "Enquiry Email" (`coworking-space-email-3`), and the sync
sets them whenever a listing's plan is saved or a claim goes through.
The old booking engine, still on for 11 pages, reads the same fields:
`booking-model` is its model ("Deposit") and the email is where its
bookings go. So a free claim of one of those pages would have switched
the engine off there and sent its bookings back to hello@, and the
owner of Workspace 6 had just been sent the claim link.

Now `sync_listing` keeps the three fields as they are on a page that
is not Verified and has the old engine on. The sign of the old engine
(changed later the same day): bookings are on while the page's
Verified switch is off, a pair this sync never writes. The first
version went by the model being something other than 1 or 0, and that
afternoon Jonathan set Workspace 6's model to "1" by hand, on purpose,
so customers pay the full price to Nomadwise (the page's script
charges a deposit for "Deposit" and the full price for anything
else). Verified takes the fields over as before. The run's report
lists the pages it left (`old_booking_engine_kept`).

Still open, and Jonathan's to decide: whether the old engine is back
in play at all, and what a page with it should do when it goes
Verified.

Who is copied on emails to spaces, as of today: everything Nomad Maps
sends has hello@ on it (owner emails and Outreach as a hidden copy,
passed-on enquiries as a visible one). The old engine's booking emails
do not: they go to the listing's address only, sent through the hello@
Gmail account, so a copy sits in its Sent folder and nowhere else.

## 7 Oct 2026: a claim page opened after our own message (migration 156)

The first follow-up sent from "Looked at the claim page" worked the
same day. Lisbon-Cowork's claim page had been opened on 4 Oct (from
Lisbon). Jonathan sent the WhatsApp from Outreach at 13:11, to the
number Google lists for the place (a French mobile). At 14:12 the
claim page was opened again, at 14:15 the page was claimed for free,
and he confirmed the owner.

The notice at 14:12 had it backwards: "Claim page opened, from
abroad... Looking from France, another country: less likely to be the
owner. The device's clock is on United Kingdom time." It was the
owner. Where a visitor is says little next to the fact that we had
just sent them the link.

- The claim link in anything sent from Outreach now says where it was
  sent (`from=whatsapp`, `from=email`), so a visit through it is known
  as an answer.
- A visit with no such mark that comes straight to the claim page
  within a week of our writing to the space is taken as "after our
  message" (this covers links already sent).
- For both, the notice's title says so ("from our WhatsApp", "from
  our email", "after our message"), the words say "most likely the
  person we wrote to", and the place is given as a plain fact. The
  look's card in Outreach says the same and comes first in the list.
- "Another country" is said more gently everywhere: "a weaker sign,
  though owners are often abroad", no longer "less likely to be the
  owner".
- A visit from one of our own devices says so in the notice (a device
  that has been signed in as a founder, or one marked internal).

The WhatsApp box (same day, his ask: "prefilled with their likely
WhatsApp number, or a Google link where I can then find it myself"):
when the line has no number, Google's number for the place is looked
up by itself as the box opens and kept on the line, so Google is asked
once per space; a number already on the line is never replaced by a
lookup. Under the number are links to the place's page on Google Maps,
a search for its WhatsApp, and its website and Instagram when we have
them.

Checked: migration 156 on the test copy (today's case, a link sent by
WhatsApp, by email with no place known, our own devices, an ordinary
visit, the links, the order of the list, the visits already kept), and
all the earlier tests again. The WhatsApp box was read by a reviewer
("No compile errors found"). Not compiled here.

Also on 7 Oct, from the same owner the same hour: his Owner account
would not take a one-sentence change, "The description is a little
long: 3,000 characters at most". The form opens with the page's own
text, and his page's text is longer than that. The limit is now 8,000,
in the form and in `owner_save_draft` (which had been cutting a saved
draft at 3,000 without saying so), and the form refuses a longer text
on Save draft too, so nothing is cut silently. His sentence was
changed on the page by hand that afternoon, with Jonathan's Go. A
"Claimed: how to get into their Owner account" template was added and
is the one Reply picks for a space that has claimed (it had offered
the "ready to claim" email). And Outreach now lists the line with the
latest activity first (his ask: "can you make most recent activity on
top"); before, lines with an address came first.


## 7 Oct 2026: a Share button on the map cards, before a space is screened

Miguel asked on WhatsApp: "is there no way to share a space from
Nomadmaps?" There was one, but only on the full page of a screened
space (behind "More"), so the card people actually see on the map had
none, and a space nobody has screened had none at all. Jonathan: "I
think there should be a share button before it's screened."

Both map cards (screened and not screened) now carry a small "Share"
button beside the status chip. It shares the name and a link,
`nomadmaps.io/?p=<Google place id>`, which already opens that exact
place for anyone, screened or not (`_openDeepLinkPlace`). On a phone
it opens the share sheet; on a computer it copies the link and says
so, because the browser's own share dialog there is unreliable. The
picture card stays on the full page only. The words and the link now
come from one place, `services/space_share.dart`, used by the cards
and by the full page. Counted as `space_shared` with `from: card` and
`screened: true/false`.

## 7 Oct 2026: a shared space shows its own name and picture

Miguel's feedback on the Share button, the same afternoon: the link
showed "Nomadwise Maps" and the app icon whatever was shared. "Add
rich data to the links. Name of place. Some copy: 'Hey, I want to
share [name] with you, a coworking location from Nomadmaps'."

WhatsApp and friends read a link's tags without running the app, so
every link to the app itself previews the same. Each space now has a
tiny page of its own, `nomadmaps.io/s/<Google place id>`, with its
name, where it is, its WiFi if tested, and a picture (the page's first
photo, else the first of Google's with a plain link, else the icon),
which sends a person straight on to the map at that place. They are
made at each build by `scripts/share_pages.py`: every screened space,
and the 25,000 most reviewed places nobody has screened yet. It is
called from `apply_migrations.py`, because that step has the database
at hand and runs before the web build copies `app/web`, and the
workflow file itself cannot be changed by upload. Its counts are in
`ci-debug/migrations_report.json` under `share_pages`. A place found
since the last build has no page yet: `app/web/404.html` sends
`/s/<id>` on to the map, so the link still opens, only with the plain
preview. Old `?p=` links keep working.

The message is Miguel's: "Hey, I want to share X with you, a coworking
space on Nomad Maps." ("a cafe", or "a spot" when Google calls an
unscreened place something else), with the WiFi speed when tested. On
a computer the whole message is copied, not only the link.

Not checked: how large the pictures are. WhatsApp leaves out a picture
that is too heavy, and then shows the name and line alone.

## 7 Oct 2026: "Managed by its owner" on a claimed page (migration 157)

A friend of Jonathan's saw "Claim this listing for free" on
Lisbon-Cowork an hour after its owner had claimed it. Jonathan: it
should say that it is claimed, without an owner sign-in link ("this
isn't useful or relevant to anyone viewing"), and done in the template
with conditional visibility, not with code.

The collection has no field to spare, so the mark rides in "Nomadwise
Offers" beside the owner's message (docs/OWNER_ACCOUNT.md has the two
Designer settings). The database says which pages
(`listing_has_owner`, test claims left out) and the sync writes only
that one field (`owner_marks()`), from the ten-minute run as well. A
full listing sync of every owned page was not used for the first
fill, because it also rewrites the booking fields and some of those
pages were set by hand.

Found while checking: that field was not empty everywhere. Five pages
still carried the old discount button's label, "Nomadwise Offers",
shown nowhere, and the template would have called them managed. The
migration notes the five as marked, so the sync empties the field on
those without an owner. A mark that cannot be written is tried again
six hours later, not every ten minutes.

Same migration: the end of Lisbon-Cowork's text. Its owner had saved
while the limit was still 3,000 characters, trimmed words to fit, and
the save cut the rest mid-word. Jonathan chose "only tidy the
endings": a full stop after "Tagus River", and the last sentence ends
"offers a well-balanced setup in one of Lisbon's most charming
neighborhoods." Done on the page by hand that afternoon, and in the
stored copies by the migration so his Owner account opens with it.


## 7 Oct 2026: the shared link's picture and wording, second pass (migration 158)

First look at the live links, the same afternoon. They work
(`nomadmaps.io/s/<id>` is served by GitHub Pages without the `.html`),
1,017 screened spaces and 5,206 other places got a page, and Jonathan
asked for two things.

"From Nomad Maps", not "a spot on Nomad Maps": the message now reads
"Hey, I want to share X with you, a coworking space from Nomad Maps."
("a cafe from", or just "from Nomad Maps" when what the place is is
not known). A place with "cowork" in its name counts as a coworking
space whatever Google calls it.

"Can the image be an image of the listing": 216 screened spaces had no
picture, Lisbon-Cowork among them, because the generator only looked
at photos chosen in the app. It now takes the first photo on the
space's nomadwise.io page first (`venue_page_facts`, as the nightly
sync last saw it). A place nobody has screened has no photo stored
anywhere; asking Google for one per place at build time would cost a
billed photo request each. Instead the app keeps the plain link it
already makes when somebody opens such a place's card
(`discovered_places.photo_url`, set through `discovered_photo()`, only
Google image addresses, replaced after three weeks), and the next
build puts it on the place's page. So an unscreened place gets its
picture from the first build after somebody has looked at it; until
then the app icon. Pages are only rebuilt by an upload: a nightly
rebuild is possible (the database can start the build) but was not
added without asking, since it is a ten minute build every night.

## 7 Oct 2026: a shared place's photo from the first share (migration 159)

Jonathan shared IDEA Spaces (a place nobody has screened) minutes
after opening it and asked whether the thumbnail could be one of its
photos. The app had kept the photo link (migration 158 worked), but
the place's page had been made before that, so it still showed the
icon until the next upload.

The page of an unscreened place now points its picture at a database
function, `place_photo(p)`, instead of at a fixed link. Asked for a
place, the function answers with a redirect to the photo kept for it
at that moment, sized for a preview, or to the app icon when there is
none. Whoever shares a place has its card open, and opening the card
is what keeps the photo, so the photo is there by the time the link
is sent. Nothing more is asked of Google.

The function's address needs the project's public key (the one the
app ships to every visitor; never the service key). The build step
that makes the pages is not given it and the workflow file cannot be
changed by upload, so `share_pages.py` reads it from the environment
when present and otherwise from the app as it is live on the site,
accepting only a key that says it is this project's public one.
Before using the address it tries the function once
(`lookup_works`); if anything is off, pages keep the picture known at
build time. The build's report says which under `share_pages`:
`live_picture`, and `live_picture_note` with the reason when not.

Screened spaces are unchanged: their picture is the first photo on
their nomadwise.io page, fixed at build time (1,016 of 1,017 had one
on 7 Oct).

Not checked before the upload: that Supabase passes the redirect
through as written, and that WhatsApp follows it. Both are looked at
on the live site straight after.

## 7 Oct 2026: a shared link opens its space at once

Jonathan opened a shared link (Haws Lisboa Coworking): the world map
showed for about ten seconds, then the space. "I think this is too
long."

The app opened a link's space only after two things had both come
back: the fresh list of spaces and the person's own position. The
position is a permission question in the browser, and until it is
answered or gives up nothing moved. Three changes:

- The space is looked for the moment the app starts
  (`_openDeepLinkEarly`): among the spaces remembered on the device,
  then one row from our own database (a screened space, else a place
  found before). Google is only asked, as before, when none of those
  knows the place.
- The fresh list of spaces no longer waits for the position either,
  for anyone: pins appear when the list arrives, and the position is
  applied when it comes.
- A place's share page now passes where the place is (`&at=lat,lng`),
  so the map opens there from its first frame instead of on the whole
  world. Links made before this still open, by the first change.

With no position yet, a card used to show a distance measured from
wherever the map pointed ("2,477.6 km" from the middle of the world
map; it would have read "0 m" with the change above). A card now
shows a distance only once the map knows where the person is, from
their device or roughly from their connection.

Checked on the live site the same hour: the picture of an unscreened
place is looked up when the link is shown (migration 159) and comes
back as a real photo for IDEA Spaces and Haws Lisboa.

## 7 Oct 2026: Instagram or Facebook when there is no WhatsApp (migration 160)

Jonathan, looking at "Looked at the claim page" for two cafes: "if
WhatsApp isn't available, maybe their Facebook page, or Instagram as
an option." Google's number for a cafe is often a landline, and many
have no address on record.

The box on the card now has Instagram and Facebook beside WhatsApp.
Neither lets a message be written from outside, so the dialog shows
the words (the same template as WhatsApp), and one press copies them
and opens the space's Instagram page when we hold it, or a search for
its Instagram or Facebook page when we do not (we keep no Facebook
addresses). The founder presses Message there, pastes and sends, and
comes back to "I sent it", which records it on the line as sent on
that channel (`admin_outreach_log_message`) and moves the card on.
Nothing is sent from here.

The claim link in the copied words is marked `from=instagram` or
`from=facebook`, and the notice for a visit through it now says "from
our Instagram message" (or Facebook), judged like the WhatsApp and
email links: most likely the person we wrote to, unless it came from
a data centre, which is how these services check links.

## 7 Oct 2026: a chat between an owner and Nomadwise (migration 161)

Jonathan, with a tour operator's chat in another app as the picture:
an open channel inside the Owner account, a list of the chats for him
on his phone from a link he can keep on his home screen, a notice when
somebody writes, and a record of what was said. "A great way of having
communication with cafes and coworking spaces, and eventually coliving
spaces, where there are ones that do not use WhatsApp", and in the
Owner account's menu "your inbox / support" with a number beside it
when something is unread.

One chat per space (`space_chat_messages`). His three choices:

- The owner is emailed what we write. Not at once: a job every two
  minutes sends what we wrote and they have not seen, a minute after
  the last of it, so several messages in a row make one email, and
  none goes when they are reading along in the chat. It goes through
  the same sender as the other owner emails, so hello@ gets its copy.
  An answer sent by email reaches hello@, not the chat (taking email
  answers into the chat needs an inbound address set up at Postmark:
  possible, not built).
- Our messages are signed with the founder's first name, from their
  profile ("Jonathan from Nomadwise"); "Nomadwise" when there is none.
- Either side can start. The founders' list shows every space with an
  owner, the chats waiting for an answer first.

The owner's side is a new tab in the Owner account, "Inbox & support",
with the number of unread messages beside it (looked up every 45
seconds, and as the chat is opened). The founders' side is the Chats
screen: in the team menus with its own number, and by itself at
nomadmaps.io/chats, which opens only the chats so it is quick on a
phone. Both sides use one widget (`widgets/chat_thread.dart`): theirs
on the left, yours on the right, "Today at 17:43" under each, one tick
for sent and two once the other side has opened the chat, a short
note above the box. It looks again every eight seconds while open;
nothing is pushed.

The founders' phones are told when an owner writes (`chat_notify`),
and tapping the notice opens the chats. The notice says who wrote and
for which space, never what they wrote: it travels through a public
notice service, and an owner's words stay in our own database. The
home-screen icon is made
from nomadmaps.io/chats/?add: that page has no app manifest on
purpose, so on an iPhone the icon opens in Safari, where the founder
is already signed in (an installed web app keeps its own sign-in).

A chat belongs to the owner it was had with, not only to the space.
Each message keeps the owner's address it was written to or by
(`owner_email`), and an owner sees only their own. So when a space
changes hands the new owner opens an empty chat and is not emailed
what we wrote to the one before; the founders still see the whole
history for the space. Found in review before it shipped.

Also settled in review: the email job marks and reads its messages in
one step, so two runs cannot send the same email twice or mark one
without sending it; an owner can send 40 messages an hour, counted
under a lock; the chat does not ask the server again while its browser
tab is hidden, so a message is not shown as read by a tab nobody is
looking at; Enter sends on a computer and makes a new line on a phone.

The email's button, and both ways of signing in to the Owner account
(the emailed link and Google), carry `?chat=<space>`, so an owner who
has to sign in first still lands in that chat.

Not in this first version: photos in a chat, closing a chat, a chat
button on the Outreach card, email answers arriving in the chat.

## 7 Oct 2026: an owner's answer by email arrives in the chat (migration 162)

Jonathan, the same evening as the chat: "Can we setup an inbound in
postmark". Until now an owner who answered the email that says we
wrote reached hello@ and the chat stayed silent.

How it works. Postmark gives the mail server an inbound address and
hands every email that arrives there to a web address of ours (its
"inbound webhook"). Each chat, a space and its owner, has a key of its
own (`chat_reply_tokens`). The email that says we wrote carries
Reply-To: `<inbound address>+<key>@...`, so the answer itself says
which chat it belongs to. `chat_inbound` takes the new words out of
the email, puts them in the chat as the owner's message (marked "by
email" under the bubble), marks what we emailed as seen, and tells the
founders' phones.

Switched on by two things Jonathan does by hand, and nothing changes
until both are done (emails keep their old ending and answers keep
reaching hello@):

1. In Postmark, on the server that sends our email: the inbound
   stream's webhook is set to
   `https://<project>.supabase.co/rest/v1/rpc/chat_inbound?apikey=<the app's public key>`.
   The key in that address is the public one the app itself ships
   with, not a secret. If that key is ever changed in Supabase, this
   address has to be changed with it.
2. In Supabase Vault: a secret named `chat_inbound_address` holding
   the inbound address Postmark shows. To use an address of our own
   later (for example at reply.nomadmaps.io, by a mail record that
   points to Postmark), only this value changes.

No function in between: PostgREST passes the whole of Postmark's JSON
to a database function with one unnamed jsonb parameter. Checked on
the live project before building: a call with the key only in the
address is accepted, and the server looks for exactly that kind of
function.

What the key is for. Anybody can call the webhook (the public key is
public), so the key in the address is the only proof, and an email
without one we gave out never becomes a chat message, whoever it says
it is from. Such emails are logged in `chat_inbound_log` (30 an hour
kept, 7 days), and counted apart from owners' answers so a flood of
them cannot stand in the way. The phones hear about one only when the
sender is a known owner, once a day for each sender and five times a
day in all, without any words the sender chose.

Kept out of the chat, each with its line in the log: automatic
answers (out of office, bounces), one of us answering the copy hello@
gets, an email for a space that has changed hands (the phones are
told), an email with nothing new in it, more than 40 messages an hour
for one space (the same count as in the Owner account), and a second
delivery of the same email. Whatever goes wrong, the webhook answers
"ok": an error would only make Postmark deliver the email again.

Finding the new words (`chat_reply_text`): Postmark's own cut when it
has one, then a cut at the first sign of a quoted message ("On 7 Oct
2026 ... wrote:" and its French, Spanish, Portuguese, German, Italian
and Dutch forms, the header block other mail programs use, lines that
start with ">", the line that names hello@, our own email quoted
without marks, a signature mark). A line like "On Google a guest
wrote:" in the owner's own words is not a quote header: those have a
date in them. Answers written under or between the quoted lines are
kept. Files are not carried over: the message says how many came, and
they can be seen in Postmark under the inbound stream (a small picture
inside a signature is not counted). Long emails are cut at 3,700
characters with a line that says so.

Two doors found open while this was checked, closed in the same
migration. Every function in the public schema can be called through
the API by anybody with the app's public key unless that is taken
away. For `send_owner_email` (migration 101) and `notify_phone`
(migration 25) it never was: anybody could have sent an email from
hello@ to any address with any words, or a notice to the founders'
phones. Confirmed on the live project for `send_owner_email` (a call
with an empty address, which stops at its first line, was accepted);
`notify_phone` was not tried, since trying it rings the phones. Both
are now for the database's own functions and the service key only;
every function that calls them runs with the owner's rights, and
`stripe_sync.py` uses the service key, so nothing that works today
stops working. Still to be read one by one, because the same default
applies to them and each needs a look at who calls it (the website's
own pages call some of these, so none was closed blind):
`nudge_github`, `nudge_started_claims`, `send_enquiry`,
`check_api_alerts`, `api_alert_once`, `summarize_quiet_visitors`,
`mark_owner_email`, `outreach_match_venue`, `report_stale_photos`.

Checked: the migration applied twice on the test copy; some fifty
emails of different shapes sent through a local copy of the API
server; a second reader's attack cases (slow patterns, floods, forged
senders), all fixed before shipping. Not seen with a real email yet:
that is the first thing to try after the two steps above.

## 7 Oct 2026: Outreach emails to claimed spaces in the same look as the others (migration 163)

Jonathan, with the chat email (in its card under "nomadwise FOR
SPACES") and an Outreach email ("Your Owner account for ...", bare
text) next to each other in his inbox: "I want it to be the same as
how the nomadwise for spaces email is styled."

Outreach emails sent through Postmark went out as text only since
migration 121, on purpose: a plain email reads as one person writing
to another. Told that a designed email to a space that does not know
us is more likely to be filed under Promotions, he drew the line:
"lets not do the branded look for first contact emails".

So the rule is by where the contact stands:

- **Claimed or verified** (they have an Owner account): the email
  carries the designed version, made by the same function as every
  other email to a space (`owner_email_html`), so a change to the
  look changes all of them at once. The plain text still travels with
  it. The unsubscribe line reads "If you would rather not hear from
  us again, unsubscribe here." with the address behind the last two
  words, as the small grey line at the foot of the card.
- **Everybody else** (a first email, a follow-up to somebody who has
  not answered, an answer to somebody who wrote to us): plain text,
  exactly as before.

The words are the template's in both cases. Not changed: emails sent
from the founder's own inbox (the other Outreach route), which are
written in that mail program.

Also seen that evening, the first real run of the chat by email: the
owner's answer by email arrived in the chat within seconds with the
quoted email taken off, and our two messages got their two ticks.
The first chat email had been refused by Postmark (the server token
in the Vault was being replaced at that moment); an email Postmark
refuses is not sent again by itself, which is still open.

## 8 Oct 2026: a crawler's networks are blocked (migration 164)

Early on 8 Oct the founders' phones said "Claim page opened" 17 times
between 05:17 and 06:45 London time, each time "from
nomadwise.io/blog/...", "Looking from Singapore. The device's clock is
on China time." PostHog showed what it was: a crawler on Tencent's
cloud servers in Singapore (43.172.x.x and 43.173.x.x, AS132203),
following the claim links on one nomadwise.io page after another. No
referrer, a desktop browser on China time, a new visitor id each
visit, and a new address every few seconds: one visit's three steps
came from three addresses within two seconds. Nothing from that
network in the three weeks before. Among them, two real visits: a
phone in Tallinn from the Workland Fahle page, and an Android phone
on the nomadwise.io home page.

Jonathan: "I want both" (no notices or counts for such visits, and
PostHog told it is a bot), and "Is it also possible to block this
activity as soon as it's identified".

- **PostHog** (done by hand the same morning, with his go): a custom
  bot rule "Tencent Cloud crawler (Singapore)", $ip in 43.172.0.0/15,
  category headless_browser. Its 25 events of that morning then read
  as Automation.
- **Blocked networks** (`blocked_networks`), seeded with
  43.172.0.0/15. A claim visit or an app event from a blocked network
  is not stored and tells nobody; the app asks once per visit
  (`visit_blocked`) and then sends nothing, PostHog included.
- **As soon as one gives itself away:** one visitor whose requests
  come from three different /24 networks within two minutes is a
  machine with a pool of addresses (a phone moving between wifi and
  mobile data makes two). Its /16 networks are blocked for 90 days and
  the phones say "A bot was blocked" once. The addresses this needs
  are kept ten to twenty minutes and then deleted.
- **Only Cloudflare's address is believed** (`cf-connecting-ip`): the
  other address headers can be written by the caller, who could then
  get somebody else's network blocked. If the database cannot read the
  address, nothing is checked and nothing is blocked;
  `admin_bot_guard()` says which, and lists the networks.
- **What blocking cannot do:** the claim page is a static page on
  GitHub Pages and is served to anybody; refusing the visit at the
  door would need a service like Cloudflare in front of nomadmaps.io.
  Claiming is never blocked: an owner on such a network can still
  claim, and that is still announced.
- **That morning's rows** were moved out of claim_visits, app_events
  and claim_visit_geo into `blocked_rows` (kept, not thrown away).
  Three had become signs of interest in Outreach: Tribal Bali,
  Hellocapitano Lifestyle Cafe, Indigo Specialty Coffee & Bakery.

If "A bot was blocked" ever names a network that looks like real
people (a mobile network, a relay such as iCloud Private Relay), the
block is lifted by deleting its line from `blocked_networks`.

Checked live the same morning: the database reads the visitor's
address (`address_readable` true), and the crawler came back after the
upload: 13 requests from 43.172.0.0/15 between 07:16 and 07:54 London
time were turned away (no notices, nothing stored). Its first events
still reached PostHog (marked as a bot there by the rule): the app gave
up waiting for the "blocked" answer after 1.5 seconds. It now waits up
to five seconds, and a later answer still silences the rest of the
visit.

## 8 Oct 2026: no "facts" anywhere an owner reads (migrations 165, 166)

Jonathan: "can we change this template to not say "facts"", then "any
reference to "facts" to be changed please". What an owner can change
is now named: "update your opening hours and contact details" (Outreach
templates, migration 165), "update your contact details" (the claim
emails, migration 166), "Update your details: hours, prices, WiFi and
contact" (claim page), "amenities" for the yes/no list of what a space
offers for work (Owner account, the team's space editor, the space
trail, the story card), "the details and photos are yours" (Owner
account, nomadmaps.io/spaces), and "Build from the details" in Page
upgrades. The data keeps its own name (`facts`, `venue_page_facts`):
only words people read changed. The live nomadwise.io pages checked
(a coworking page, the coworking list, the home page, the old "add my
business" page) had no "facts" in them.


## 8 Oct 2026: sign-in reminders as a Sequence (migration 167)

Jonathan: a "super friendly reminder" for spaces that claimed but never
signed in, then "clearly illustrate it within the Nomad Maps admin
area ... what spaces are included in sequencing and what the sequencing
route is and also for the ability for us to switch that off ... either
all together or for each individual email or listing". Chosen: two
emails, day 7 and day 21, with the wording he approved.

Who: a space claimed by its owner (not a test), with the claim
approved, never signed in to the Owner account. Email 1 goes 7 days
after the claim (and at least 2 days after approval); email 2 goes 21
days after the claim (and at least 10 days after email 1). Signing in
at any point takes the space out. Each email goes to a space once,
whatever happens (`sequence_sends`). Runs every morning at 09:10
London time (cron `signin-reminders`), with one phone notice listing
what went.

Switches, in Control centre > Sequences: the whole sequence, each
email, and each space. All start on. The tables are `sequences`,
`sequence_steps` and `sequence_exclusions`, so a later sequence can
reuse the same screen.

Also in 167: link-checkers at owners' mail providers open the claim
link with a scrambled code (a "From email/WhatsApp" visit to an
unknown claim page). Those no longer send a phone notice. A real
claim link always matches a space, so real owners still notify.

## 8 Oct 2026: Country picker on New spaces cards

Jonathan: "country doesnt have a dropdown like region and location
have". COUNTRY is now tappable like REGION and LOCATION, picking from
the site's Countries; the choice is saved on the space. The Region
picker then lists that Country's Regions first.

## 8 Oct 2026: no "finished a visit" phone notices (migration 168)

Jonathan: not useful when it pings his phone. The 5-minute job
`summarize-visitors` (migration 27) is stopped; the function stays so
it can be switched back on with one line (in the migration's header).
Other phone notices are unchanged.

## 8 Oct 2026: Ask Claude which Location (migration 169)

Jonathan, on the map of nearby spaces: "maybe its possible to run a
search to ask claude or google to check" (he chose Claude), then
"giving me a choice would be great ... and then if you can learn each
time so that over time you get it more right", and "I could even
provide a reason why I selected the option I chose."

On the map screen, "Ask Claude" sends the space's position, Google's
names for its area, the Region's Locations, the Region's listed places
with their Locations, and his earlier choices with his reasons. Claude
offers up to three options (an existing Location, or a well-known
area name to create as a new one), each with a reason; no options
means the Region page alone. He picks one, may write why, and that is
kept (`location_asks`). Later questions in the same Region carry his
choices; the ones where he went against Claude's first option are
sent for every Region. That is how it learns: from his decisions, not
from a model being retrained.

Needs a Claude API key in the Supabase Vault as `anthropic_api_key`
(he adds it). Model `claude-sonnet-4-5` unless a Vault entry
`anthropic_model` says otherwise. Capped at 50 questions a day.
Choosing a new Location opens the usual new-Location page, filled in,
and the space waits for it.

Also: a Region with no Locations now says so on the map, instead of
"Nothing points to a Location".

## 8 Oct 2026: clearer "When" on Sequences (migration 170)

Jonathan asked what "with a copy to hello@" meant. It now says: sent
from hello@nomadwise.io, with a hidden copy of each email in that
inbox so there is a record of what went.

## 8 Oct 2026: Outreach, one card per space, and what it was about (migration 171)

Jonathan: "why are there 2 boxes here for the same space?" (Lisbon
Cowork) and, on Sierra Cartel's GST thread, that some imported trails
are not relevant to outreach. He chose all of the following.

- One card per space. A line Outreach made by itself for a space
  (source listing or claim, nothing ever received on it) is folded
  into the space's other card, every night (cron `outreach-fold`).
  Seven pairs written to from two addresses were joined by hand:
  Lisbon Cowork, KAPTAR, The Work Loft, Ofis Voyvoda, Nomio, Monday,
  ViOS. Avila (two locations) and Selina (several teams and places)
  were left as they are. A second address goes into the notes.
- A topic on each card, set for the 85 from the inbox and forms by
  reading each trail: Listing, Booking, Partnership, Other business,
  Removed or not a fit, User recommendation. Changeable from the card
  menu ("What it was about").
- Other business and Removed or not a fit are set aside under the
  chip "Not for outreach", out of the list and the numbers, still
  found by searching. A space that has claimed or pays is never set
  aside.
- New template `reply_we_know_you` for spaces known from a booking or
  partnership, picked first for those when they are on the site.

## 8 Oct 2026: our own new spaces go straight on; Candidates search (migration 172)

"Life According to KAWA" (added by Jonathan on the spot in Dubrovnik)
never reached the Pages tabs: its review was recorded as Rejected (the
Reject button sits beside Approve), so the space stayed hidden. It was
approved by hand the same morning with his Go. Now a new space added
by a founder or a team member is approved as it is saved, and Reject
in Review submissions asks first. Candidates has a search box that
filters as you type (name, address or city; admin_candidates p_q).

## 8 Oct 2026: live pages without a Location (migration 173)

Jonathan asked for one place to work through every live page with no
Location. Control centre > Clean-up > No Location lists them (40 on
8 Oct) with the suggestion where there is one. For each: use the
suggestion, choose on the map (with Ask Claude) or from the list,
make a new Location, or mark that no Location is fine (kept as
`website_location_override = 'none'`, with Undo). A chosen Location is
set on the Webflow item and the item published again by the website
sync (`website_location_apply`); a new one is linked once it exists
(`website_new_location`). Every change to a live page starts from a
founder's press that first says exactly what changes.

## 8 Oct 2026: small unsubscribe line in plain Outreach emails (migration 174)

Jonathan: "the unsubscribe link should be styled and smaller and a
shorter link". Plain Outreach emails (to spaces that have not claimed)
now carry an HTML version that still looks like a personal email (no
logo, card, pictures or buttons), with the last line in small grey
type: "If you would rather not hear from us again, unsubscribe here."
The address sits behind "unsubscribe here". Claimed spaces keep the
designed card (migration 163).

## 8 Oct 2026: a lighter map, to stay inside the data allowance (migration 175)

Supabase: 6.65 GB sent of the free plan's 5 GB this cycle (grace
period until 7 Nov 2026). Measured: each map open read every column
of every space, about 15 MB (3.7 MB compressed), mostly Google's full
answer per place, links to all its photos and the nightly photo
notes. About 75 opens a day made the total.

Now the map asks map_venues(): the columns it reads, Google's answer
cut to what the app shows, and one photo per space (no 1,000-row cut
either: 22 spaces had been missing from the map). A card or a space's
page asks for that one space in full when opened, so photos are as
before. A copy fetched in the last 20 minutes on the same device is
used as it is. Measured on the live data: about a quarter of the
compressed size, and repeat opens within 20 minutes send nothing.

## 9 Oct 2026: crawler gets an empty map; founders' devices are ours; failed sends retried (migrations 176, 177)

- map_venues() answers a visit from a blocked network (the Singapore
  crawler, migration 164) with an empty list, so it no longer spends
  the data allowance.
- A device where a founder signs in marks itself as a team device:
  it sends no analytics from then on (as nomadmaps.io/#internal) and
  is added to team_devices. Jonathan's phone was added by hand.
  nomadmaps.io/#public lifts it on a device.
- Owner emails keep the exact payload sent. Every 20 minutes a send
  that failed on the way (timeout, no answer, 429, 5xx) is tried again
  as it was, up to three tries within six hours. Refusals that would
  repeat (bad or inactive address) are not retried.

## 9 Oct 2026: New spaces cards show photos; new pages join Outreach (migration 178)

1. Jonathan, on Control centre > Pages > New spaces: "this isn't giving
   me understanding that i can update the photos". Each New spaces card
   now has a photos line under Country / Region / Location / Nearby,
   with Add photos (or the chosen photos and Edit photos). Photos
   picked before queueing are kept: the suggestion step only fills in
   photos when none were chosen.
2. Jonathan, on Level39 (shortlisted, approved, published 9 Oct): a
   page we approve should reach cold outreach, with an address when one
   can be found, to test how many go on to claim and sign in. Until now
   such a space reached Outreach only through "Bring in listed spaces".
   Now venues.new_page_live_at is set when an approved page is marked
   released, a trigger makes its Outreach line the way "Bring in listed
   spaces" does, its website is read for an address before the others,
   and Outreach opens on a New pages card that counts live, address,
   written to, opened the claim page, claimed, been in the Owner
   account. Nothing is sent by itself; the hello is written by hand
   (template invite_new_page). Pages approved since 6 Oct 2026 and live
   already are counted from when the migration ran.
   Leonie has not yet approved the outreach framework; sending this
   first hello is Jonathan's own test.
3. The address finder (webflow_enquiries.py) now prefers community@,
   members@, enquiries@ and similar, and tries press, careers, events,
   accounts and personal first.last addresses last. On Level39's
   contact page that picks community@level39.co (general enquiries).

Checked: migration 178 applied twice on the test copy; a page going
live got one line (and only one on the next sync run), an owned page
got none, a page never approved in Pages was left out, the address found
afterwards reached the line, and the count followed it through written
to and claimed. Dart reviewed by reading (no SDK here).

## 9 Oct 2026: the email box on a phone, and the new-page hello reworded (migration 179)

Jonathan, writing to Level39 from his phone: "Could look better on
mobile". On a narrow screen the email box now uses the screen's width,
the template name is cut with dots instead of running under the arrow,
the subject wraps, the email shows at full length, Cancel is the cross
at the top, and the two ways to send sit side by side ("My own inbox",
"Send from here"). A first email is headed "Write to", not "Reply to".
Then: "The message can be worded better. Maybe starting with 'We just
wanted to you let you know that we've listed your coworking space on
Nomadwise.io...'". The hello now opens "We just wanted to let you know
that we've listed {space} on nomadwise.io" (the space's name, as the
same words go to cafes), subject "{space} is now listed on Nomadwise".
Changed only if the template was not edited in Outreach since.

## 9 Oct 2026: first Outreach emails, plain but professional (migration 180)

Jonathan: "I would ideally like the outreach email to have a balance
between no styling and looking professional". He had chosen plain
first emails on 7 Oct so they land in the inbox rather than under
Promotions, so the middle way keeps what helps there (no pictures, no
logo, no card or background, one column of text) and tidies the rest,
in the HTML version only: the claim address becomes one red "Claim
your page" button, other addresses are shown short
(nomadwise.io/coworking/...), the sign-off becomes a small signature
under a thin line (Jonathan; Nomadwise in red, nomadwise.io), slightly
roomier type, and the small grey unsubscribe line stays. The plain
text sent alongside, emails to spaces that have claimed (the designed
card) and emails sent from a founder's own inbox are unchanged.
Checked on the test copy with the Level39 hello, and a phone-sized
picture shown to Jonathan.

## 9 Oct 2026: "Not a person" in Claim journeys (migration 181), and "Optimised to be found"

1. Jonathan, on a Claim journeys card with a scrambled name from our
   email: "This is bot, I have no option", and then "Yes please label
   Instagram or Facebook correctly". Each card now has "Not a person"
   beside "This was me" (undo: "Was a person"); the buttons wrap under
   the outcome on a phone. Two kinds are marked by themselves: a mail
   system checking the link in our message (the scrambled name, as
   migration 167 already kept from the phone), and Instagram's or
   Facebook's own servers opening the link in a message (Meta's
   networks; a person reading the message opens it from their own
   connection). Such a visit sends no phone notice, is not "Looked at
   the claim page" in Outreach, and is not counted; the eye in Claim
   journeys shows them, labelled with why. A link we sent by Instagram
   or Facebook now reads "Arrived through our Instagram message".
   The PostHog log (Claim page: journeys) labels Meta's servers
   "Instagram/Facebook link check" in its bot column.
2. Leonie's review, agreed by Jonathan: "Optimised to be found by
   Google and AI assistants" (was "Page built to be found..."). Changed
   in the claim page's free plan list, the Owner account's billing
   panel and nomadmaps.io/spaces. The live Webflow page "List my
   coworking space" still says "Found by Google and AI assistants" and
   uses "facts" three times; those wait for Jonathan's Go.

## 9 Oct 2026: "Not a person" in Claim journeys; Instagram and Facebook link checks (migration 181)

Jonathan, on a Claim journeys card with a scrambled name from our email:
"This is bot, I have no option". And, on a visit to Ohana that came
from Instagram's own servers in Ireland after an Instagram message:
"Yes please label Instagram or Facebook correctly".
Now: bot_visitors holds visitors that are machines. The claim page ping
notes them by itself (a mail system's scrambled link; any visit from
Meta's published networks, AS32934, which is Instagram or Facebook
opening the link in a message) and tells nobody. Claim journeys leaves
them out of the cards and the numbers (the eye shows them, labelled with
why), and every card has "Not a person" (undo: "Was a person").
claim_lookers leaves them out, so they are not "Looked at the claim
page" in Outreach nor counted on New pages. Already recorded: every
scrambled-name visit from our messages, and the two Meta checks seen
(Library Cafe 7 Oct, Ohana 9 Oct). The PostHog activity log labels
Meta's addresses "INSTAGRAM/FACEBOOK LINK CHECK".
Checked on the test copy: a Meta visit and a scrambled link are noted
and leave the counts; a person's visit stays; marking and undoing by
hand work. Dart reviewed by reading.

## 10 Oct 2026: price sentence said once (migration 182)

Jonathan, on the hello to Level39: remove "monthly or yearly" (the price
words already say "a month or ... a year"). As migration 122, for the
templates written since (reply_we_know_you, invite_new_page): "for
{price_words}. Cancel any time."

## 10 Oct 2026: outreach emails close as a letter (migration 183)

Jonathan, on the hello to Level39: "We will not write again unless you
reply. this should not be said. we can finish it with Kind regards,
Jonathan Heavens, Cofounder - Nomadwise.io". The sentence is gone from
every template (in invite_listed with the unsubscribe sentence after it;
every email already ends with the small unsubscribe line). {signoff} in
an email is now "Kind regards, / Jonathan Heavens / Cofounder -
Nomadwise.io"; WhatsApp keeps "Jonathan, Nomadwise". In the HTML version
the name and role sit as a small signature under a thin line.

## 10 Oct 2026: a friendlier hello (migration 184)

Jonathan: the hello to a new page read "too salesy", and "Cancel any
time" did not flow; "I want it to be communicated as though we are
friendly, we've done a nice thing and they can claim and manage their
listing if they wish". The template now says what we did, that being
listed is free and nothing is needed from them, that they can claim the
page if they wish (the button), mentions Verified once with no price
("you will find the details in your Owner account"), and ends "We hope
it helps a few more people find you." Subject: "{space} is now on
Nomadwise".

## 10 Oct 2026: signature "Nomadwise.io" all in red (migration 185)

Jonathan: "the .io in the Nomadwise.io is not red, think this should be
also red?". The whole word is now red in the email signature.

## 10 Oct 2026: the designed email goes to Spark through the clipboard (migration 186)

Jonathan, with the Level39 hello pasted into Spark on Windows as bare
text: "how can i go about sending it with the styling ... with the button
etc.". A web page cannot hand a designed email to Spark, but it can put
one on the clipboard. "From my own inbox" now copies the email as HTML
(the same design as an email sent from here: the claim button, short
links, the signature, the small unsubscribe line) together with the plain
text; pasting into the body of a new email in Spark keeps the design. On
a Mac the draft then opens with address and subject only, for the email
to be pasted in. "Copy the email" does the same. Where the browser
refuses, the plain text is copied as before. admin_outreach_email_html
(founders only) gives the app the HTML; nothing is sent or stored.
Not yet seen in Spark itself: Spark may simplify the button to a link.

## 12 Oct 2026: Outreach buttons and the New pages list, CRM style

Jonathan, on the New pages list with its large round red "Write the
hello": "can these buttons ... be better ui/ux please. this should be
like a premium style system, like hubspot". Outreach now uses compact
control-centre buttons (controlCentreButtons in theme.dart): 36 px tall,
8 px corners, 13.5 px text; the main action red and flat with a soft
shadow, second actions white with a grey edge, quiet actions grey ink
(red on hover). Dialogs keep the app's own look. Each New pages row now
reads like a CRM list: a small tile for the kind of place (coworking or
cafe), the name with a coloured status label (Ready to write, Needs an
address, Written to, Opened claim page, Claimed, In Owner account), the
address, the detail with dates, and the action on the right (under the
text on a phone). "Write again" is a white button, no longer red text.
Other control-centre screens can take the same style later.

## 12 Oct 2026: the control centre search, always in view

Jonathan: "in the admin, i don't have an easy search bar where I can
search and access info about a listing. i have to think more about where
to go to find a space to then message a coworking space". The search
already existed but sat behind a magnifier on the control centre's
home only. Now a "Search spaces" box sits at the top of the menu down
the left, on every tool, and Ctrl+K (Cmd+K on a Mac) opens it from
anywhere. On a computer it opens as a panel in the middle of the
screen. Each space shows its kind, where it is, whether its page is
live, Verified or claimed, and how to reach it (the owner, the
addresses found on its website, its website and Instagram), with
"Write to them" first: it opens Outreach searched for that space, all
stages. Their Owner account, Open page, Open the space, Show in list,
Listing plan and History follow.

## 12 Oct 2026: the map's spaces served as a file (data allowance)

Supabase, 15 Sep to 15 Oct: 7.63 GB sent of the free plan's 5 GB. The
grace period is used once; going over again next cycle (from 15 Oct)
would restrict the project, with every request refused. Since the
lighter map (migration 175, 8 Oct) the project still sends 100 to 200 MB
a day, about the whole allowance over a month, most of it the map's list
of spaces (about 0.85 MB each time the map opens).

The site's build now writes that list to data/map.json, served by the
site's own hosting at no cost to the database (scripts/export_map.py).
It asks as a signed-out visitor, so the file holds exactly what a
signed-out visitor may see. The build also runs once a night at 06:17
UTC, after the nightly data job, without rebuilding the Android app, so
the file is at most a day old: a space approved during the day shows on
the map for signed-out visitors after the next upload or that night.
Signed-out visitors read the file; signed-in people (founders, owners,
anyone who added a space) still ask the database, so their own pending
spaces show as before. If the file is missing, older than three days,
or holds too few spaces, the app asks the database as before. The
build's report: ci-debug/map_export_report.json. If this is not enough,
the fallback is Supabase Pro ($25 a month, 250 GB).

## 14 Oct 2026: a follow-up only after interest, and not too soon (migration 187)

Jonathan, on Enosta Space (Da Nang): we wrote on WhatsApp on 10 Oct;
on 12 Oct the claim page was opened through that message, twice, and
the details were begun. "Write again" offered the words for a stranger
("Someone opened the claim page ... If that was you"). He asked for a
follow-up in its own words, but "only if detecting that there is some
potential interest", with a good gap after the first message.

Two templates: followup_after_ours (email) and followup_after_ours_wa
(WhatsApp, Instagram, Facebook): "Just checking in after my message
about your page for {space} ... Claiming is free, and you can pick it
up here". Outreach picks them by itself only when we have written to
the space once, they have not answered, and the claim page was opened
after our message. The visit box on the card then says when the
follow-up is due: three days after our message ("Best to wait before
following up: due Fri 16 Oct"), then "A follow-up is due". Once it is
sent nothing further is suggested. Without a sign of interest nothing
is suggested at all.

## 15 Oct 2026: owner photos change one at a time; prices are a guide

Jonathan: adding photos in the Owner account must not wipe the
photos we picked for the page. Before, the list started empty and,
once approved, whatever the owner added replaced all five (one new
photo left the page with one). Now the Photos box opens with the
photos the page shows today, in page order, the first marked "Main
photo". Each has Replace, Make main and Remove; a free space after
them adds more, up to five. The rest stay as they are. The list is
only saved once the owner changes it, so an owner who edits only the
prices or hours leaves the page's photos (and our own top-ups) alone.
The last photo cannot be removed: an empty list means "no change" to
the website push, so removing it would do nothing.

Also Jonathan: the Prices box now says it is a general guide, not the
full menu (cafes) or price list (coworking): nomads use a typical
price or two to see roughly what a visit, or working there, costs.

Leonie (same day): description sections pick their heading from a
list (Location, Desk Setup, Food & Drinks, Wi-Fi & Power, Meeting &
Call Rooms, Community & Events) or the owner types their own. "Add a
section" opens that list, with "My own heading" at the bottom (the
box then opens ready to type); each heading box has an arrow to
switch to one from the list. Headings already used are left out of
the add list. The help text under "About your space" now also says
that the more detail an owner adds, the easier it is for people to
find them through search engines and AI assistants (Jonathan).

## 16 Oct 2026: sign-in links that a mail checker cannot use up

Cafe AMANO (Berlin, a company mailbox): the button in the sign-in email
brought them back to "Email me a sign-in link", every time. Supabase's
own link ({{ .ConfirmationURL }}) signs in the moment it is opened and
works once; company mail systems (Outlook's Safe Links and the like)
open every link to check it before the person does, so the real click
found it spent. It also only worked in the browser that asked for it.
The Magic Link and Confirm sign up templates now point to nomadmaps.io
with the link's token (?token_hash=...&type=...). The app opens
SignInLinkScreen, which signs in only when the person presses Continue
(a checker never presses), in any browser or device; then the Owner
account, or for a confirm email, the Owner account when the person has
a space or a claim and the map otherwise. A spent or old link says so
and offers a new one. The "?chat" return from the chat email is not
carried through the new link; the owner lands on their account.
Templates: docs/EMAIL_STYLE.md (pasted into Supabase by hand, after
this build is live).

## 19 Oct 2026: reorder photos on the admin photo page

Change request 8. On the admin photo page (Website pages and Page
upgrades both use it), changing the order meant copying a link out to
a notepad, pasting another into its slot, then pasting the first one
back. Each slot now has a drag handle on its left and up and down
arrows on its right: drag a photo to any position, or move it one
place at a time. The first slot is still the main picture, and the
numbers on the suggested photos follow the new order. Only the order
changes; the links themselves are not touched, and nothing is saved
until Save is pressed, as before.

## 19 Oct 2026: owners list newest first, with All, Verified and Free

Control centre, Owners tab. The listings with an owner were two lists,
every Verified one above every free one. They are now one list,
newest first: by when the owner's claim was approved or the space went
Verified, whichever is later, so a free owner who upgrades moves back
to the top. Each card says which and when ("Claimed 12 Oct 2026" or
"Verified 18 Oct 2026"). Three buttons above the list narrow it to
All, Verified or Free, with a count on each; Verified matches the
badge on the card. A legacy page with the Verified switch on in
Webflow but no plan here counts as Free and keeps its warning.

## 19 Oct 2026: three small control centre clean-ups

From the V1 change requests list.
- Change request 6: the review card for a new page no longer shows
  an opening-hours line ("No opening hours known" or a summary). The
  hours fill themselves in from Google, so the line only added noise.
  The Edit page still has the seven day fields for the rare page
  whose Google hours are wrong.
- Change request 7: the "Start the run now" button under "Approved,
  being created" is gone. Approving already starts the run and it has
  never stuck. If a page is still there after ten minutes, the text
  says where to start it by hand on GitHub.
- Change request 10: the Released tab said 300 because the list only
  loads the newest 300 pages. The tab now shows how many pages are
  live in all (counted in the database), and the line under the
  search box says how many are listed and that search finds the rest.

## 19 Oct 2026: euro sign in the Verified offer email

The "Copy offer email" text on Listing plan said "99 EUR a year" when
the space's country had no price set. Prices are always written with
the currency sign, so it now says "€99 a year". (Whether the two copy
buttons stay at all is change request 11, Leonie's call.)

## 19 Oct 2026: forms.app sign-ups on the Candidates list

Jonathan: the spaces that signed up through our old forms.app forms
and are not on nomadwise.io yet should be a list added to Candidates,
with all the relevant info from the form, and "next on the list to
review". They asked to be listed, so they come first.

- Migration 188 adds a small table of sign-ups (a sign-up has a name
  and an address, not a Google place id yet) and three calls: list the
  open ones, queue one, set one aside.
- Candidates shows them at the top, under "Asked to be listed", with
  everything the form gave: address, contact, website, Instagram,
  features, WiFi, prices, and our earlier contact with them. Hidden
  while searching.
- On each card: "Find on Google and queue" (search Google, check it is
  the right place, queue it; from there it is a space like any
  candidate and nothing reaches Webflow without Approve), or "Not for
  the site" with a reason, as for any candidate. Nothing is deleted.
- Next up in the control centre shows "Decide a sign-up" before every
  other job while any are open.
- The rows (names, emails, phone numbers) are NOT in the repository.
  They are added once in the Supabase SQL editor from a file kept
  outside GitHub: 14 spaces, the 10 good fits first, then the 4 marked
  "Unclear: Leonie to decide".

## 20 Oct 2026: US city pages, and a new Region from the card

Jonathan, adding two Florida spaces (Daytona Beach, Ocala): in the US
a Region cannot be a state, because there are cities and then
Locations inside them. The site already answers this: a US Region is
one city or metro area, named "City, ST" (Duluth, MN), with the state
only in the page address (united-states-minnesota-duluth). The 11 US
Regions on the site all follow the country-state-city address; the
newest also uses the "City, ST" name. Neighbourhoods are Locations
(Lincoln Park in Duluth) and stay optional.

- The New Region form, for the United States: the name is filled in
  as "City, ST" from Google's address, a State box (also for India)
  feeds the address and accepts "FL" or "Florida", a short note
  explains the rule, and a US Region cannot be made without a state.
- The Region picker on a New spaces card now starts with "Needs a new
  Region (not on the site yet)", the same as on the Edit page, and
  it stays visible while searching. It opens the form filled in from
  the space; the sync makes the Region and links the space to it.
- Jonathan, same day: "can you set it similar to how to choose a
  location, in terms of ask claude etc". Tapping Region on a New
  spaces card now opens "Which Region?" (migration 189), built like
  the Location map: Google's address for the space, the nearest
  Regions on the site with their distance (tap one to use it), a first
  verdict (the nearest Region when within 25 km, else "probably a new
  Region"), and Ask Claude. Claude gets the address, the nearest
  Regions, how Regions in that country are named, and Jonathan's
  earlier Region choices with his reasons, and offers up to three
  options: an existing Region or a new one named the site's way
  ("Daytona Beach, FL", with its state). A new one opens the New
  Region form already filled in. "Full list" opens the old picker.
  Same Claude key and model as the Location question; 50 a day.

## 20 Oct 2026: Outreach number boxes the same size

Jonathan: "this could be styled better. the boxes are different
heights" (Outreach, New pages: Live, Have an address, Written to,
Opened the claim page, Claimed, In their Owner account). Every box is
now the same height and the six share the row evenly (three a row on
a phone), labels up to two lines.

## 20 Oct 2026: "Add a tag" asks who you are first

Leonie spotted that "Add a tag" on every listing page still opened the
old recommend form (/old-add). Jonathan: "when add a tag is clicked, it
takes to a new screen in nomadmaps which asks are you the coworking
space or a user (not using the word user). If coworking space then to
claim page if user then to a user form where they can complete info.
This then flows into nomadmaps admin, in a simple way, for me to work
through".

- nomadmaps.io/?tag=<slug> opens "Add a tag to {space}" with two
  cards: "I run {space}" (to the claim page, free) and "I have worked
  from here" (to the tag form).
- The tag form: the tags the listing pages use as chips (plug sockets,
  quiet room, aircon, good for calls and so on), "Anything else?",
  when they were last there, optional name and email.
- It lands in the existing Suggested updates list (control centre,
  Owner changes) as "Tags to add", with the picked tags written out,
  and pings the phone. Add the tags to the page, then Mark done, or
  Dismiss. No new table: the same report as "Something need
  updating?" (migration 94), kind "tags".
- On Webflow (after this is live, with Jonathan's Go): the "Add a tag"
  link on the listing template points to https://nomadmaps.io/?tag,
  and the site footer script adds the page's slug to it, as it does
  for ?claim and ?update.

## 20 Oct 2026: our own chat on nomadwise.io (migration 190)

tawk.to came off nomadwise.io (it had collected enquiries since March
that nobody saw). Jonathan: a chat box powered by Claude in the
Nomadwise voice; it guides owners through claiming towards Verified
and answers visitors about spaces and the site; a phone alert when a
chat starts; a Chats inbox in Nomad Maps in the tick-off style, where
he can take over and reply live, or by email if they left; every
conversation kept. Keep it light (the database is over its free data
allowance).

- The box: nomadmaps.io/chat.js (app/web/chat.js), added to every
  nomadwise.io page by one small Webflow site script. The build fills
  in the database's public address and key (scripts/export_map.py, from
  the same GitHub secrets the app uses). Nothing is asked of the
  database until someone writes; then it looks every 2 seconds while
  an answer is coming, every 10 seconds while the box is open, and
  stops when it is closed or after 15 quiet minutes.
- The assistant: Claude through pg_net (the key and model in Vault,
  as for Ask Claude), told what the page is about from our own data
  (the space, or the spaces of that Region or Location with WiFi,
  facts, hours and page links; any Region the visitor names). It says
  it is an assistant if asked and never claims to be a person or names
  the model. Owners are pointed to claiming (the exact claim link on a
  listing page), the Owner account and Verified (no price quoted).
  When a person is needed it says Jonathan will pick it up and asks for
  an email; the chat goes to the top of the inbox and the phone is
  told.
- Limits (tightened the same day: "can you put tighter restrictions
  in place if someone hammers it"): the assistant answers at most 60
  times a day and 1,000 a month in all, 12 times in one chat, 20 times
  a day for one connection, 400 tokens an answer; one connection may
  send 15 messages an hour, 40 a day, start 3 chats a day, one message
  every 3 seconds, and the same words twice in a row count once; 20
  new chats an hour and 80 a day in all; 800 characters a message;
  blocked networks refused. Past an assistant limit a kind holding
  message asks for their email (no cost), and the first time a day an
  overall limit is reached the phones are told. Worst case about $1 a
  day and $15 a month.
- The inbox: Chats, Website tab (the phone notice opens it). Waiting
  for you first (the assistant asked for a person, or they wrote after
  you took over), then the ones the assistant has; a tick on each row
  marks it done, Done list to reopen. In a chat: Take over / Let the
  assistant answer, Add their email, Their page, Mark done. Writing
  takes it over. They see your reply live if on the site; if they left
  and gave an email, it is emailed a minute after your last message
  (site_chat_email_sync, every two minutes), logged in the Email log
  as kind site_chat.
- Every message is kept (site_chats, site_chat_messages).
- Same day, first real chat (Koh Lanta, answered by the assistant,
  phone told): on a phone the chosen Chats tabs (Website, Open) were
  dark text on a dark chip. Their colours are now set: white on dark
  when chosen, dark on white otherwise, no tick.
- Same day: the assistant is told to write plain text, but it still
  wrote **Escape Cafe** with stars. Migration 191 cleans every
  assistant message as it is saved (bold, markdown links, headings)
  and cleaned the ones already saved. "Their page" in a chat shows
  only for someone who runs a space ("Their page isn't relevant if
  it's a user").

## 20 Oct 2026: Page upgrades, a calmer control centre

Jonathan and Leonie: "we're trying to tidy up the control centre, so
its less overwhelming". Suggestions from visitors are not owners'
changes, and Leonie suggested wrapping the quality work in Page
upgrades.

- The menu item Page upgrades now has three parts, switched at the
  top: Suggestions (from visitors: tags to add, something changed),
  Clean-up (Closed, Not for the site, No Location) and Upgrades
  (titles and text, photos: what Page upgrades was before). The number
  beside it in the menu counts suggestions, closed places and drafts
  waiting for a Go. It opens on the first part with something waiting.
- The control centre shows Owners and Pages only. Owner changes are
  owners' changes only. The To do line and its count leave out
  suggestions and closed places (they are counted in Page upgrades).
  "Next up" still offers them, and its button opens the right part.
- Back (or the arrow on a phone) leads from Page upgrades to the
  control centre. On a laptop the menu does.

## 20 Oct 2026: where the website chat shows

Jonathan: not on any blog article ("it's going to disrupt and affect
conversion"). The chat box now shows only on the homepage, About us,
coworking listing pages (/coworking/...), and the Country, Region and
Location pages (/country/..., /region/..., /locations/...). Everywhere
else chat.js stops before drawing anything. A chat already started
carries on when the visitor comes back to one of those pages.

## 20 Oct 2026: the website chat on chosen blog articles (migration 192)

Jonathan: try the chat on a few blog articles that get readers but few
clicks to providers, never on articles that already sell well, to see
whether a question answered leads to a sale. "Build it" with the ten
he approved: best-esims czech-republic, pakistan, indonesia,
south-america, global, thailand; best-vpn japan, for-streaming,
south-korea, for-bbc-iplayer (90 days to 20 Oct: 2 to 9 clicks per 100
views, against about 21 for eSIM and 8.5 for VPN). Review articles,
the Portugal and Malaysia VPN pair and anything converting normally
were left out on purpose.

- The list lives in Supabase (site_chat_pages) and is changed in Nomad
  Maps: Chats, Website, Blog articles (paste an address to add, minus
  to take off). chat.js reads it at most once an hour per visitor, so a
  change reaches the site within the hour. The database also refuses a
  chat on an article that is not on the list.
- On an article the box says "Need a hand with anything, or have a
  question about this article?" (Jonathan's words, 21 Oct), with one
  "Help me choose" button.
- chat.js sends what it reads from the article (title, headings, the
  opening text and the names on the provider buttons) with each
  message. The assistant uses it to help them choose among what the
  guide recommends; it never states a price or discount, never writes
  provider addresses (it points to the guide's buttons, so the
  affiliate tracking holds), sends order and refund problems to the
  provider, and does not bring up coworking unless asked.
- Every new chat already told the phones; on an article the notice
  says "New chat on a blog article". Those chats carry a "Blog article"
  chip in the inbox.
- PostHog gets nw_chat_opened and nw_chat_started (chat_page: blog or
  site), so we can see whether people who chatted went on to a
  provider. Judge it after six weeks against each article's previous
  six weeks; stop early on any article whose clicks fall.

## 21 Oct 2026: Outreach, calmer filters and contact form

- Filter pills (Jonathan: "the spacing on the pills filters could be
  closer together. Make it look more premium"): the view switch, the
  who row and the stage row are compact pills now, without the extra
  tap padding that spread the old chips apart, each number in a small
  badge (a zero shown faint). Same choices, colours and behaviour.
- Edit / Add contact (on a phone it was "big in terms of text", with
  words cut off in half-width boxes): on a phone it opens as a full
  page with Save at the top right, one field to a line, in sections
  (The space, How to reach them, Notes), smaller type and a small icon
  in each field. Kind, and for a new contact how we know them, are
  pills instead of drop-downs. On a laptop it stays a dialog, two
  fields to a line. The fields saved are unchanged.

## 21 Oct 2026: the free owner plan is called Claimed

Jonathan: "Basic" (the old name) and "Free" do not sound attractive.
Agreed: **Claimed**. The steps read Listed (we made the page, no
owner) -> Claimed (an owner runs it, free) -> Verified (paid). "Free"
stays as the price ("Claiming is free"), not the name.

- Done now, in Nomad Maps only (what founders see): the Owners filter,
  the Listing plan switch (Listed or Claimed, by whether there is an
  owner, and Verified), claim approval cards, Remove owner ("goes back
  to Listed"), Enquiries, Outreach, the claim journeys, analytics, the
  owner answers and the Owner account preview bar.
- Waiting for Leonie's OK (owner-facing wording, standing rule): the
  claim page plan card ("Free" and "Everything in Free, plus:"), the
  Owner account (the "Free listing" label and the plan card), and the
  "List my coworking space" page on nomadwise.io. Owner emails only
  say "free listing" as a description and can stay. Optional: a
  "Claimed by owner" mark on listing pages.

## 21 Oct 2026: Page upgrades is now Quality, with Price check inside

Jonathan: "put price check within page upgrades and change the name of
page upgrades to Quality". The menu item is Quality, with four parts:
Suggestions, Clean-up, Upgrades (titles and text, photos) and Prices
(what Price check was, unchanged inside). Price check is gone from the
menu down the left and from the phone's tools menu; ?admin=prices and
?admin=upgrades open Quality at the right part. The number beside
Quality adds the price changes waiting for a Go.

## 21 Oct 2026: enquiries become business (migration 193)

Six "Research Form" emails from one nomad (Ellie, a team of two, six
spaces in Ho Chi Minh City District 1), assigned to Jonathan by Leonie
in Spark. They are the Send an enquiry pop-up, which already files into
Control centre, Owners, Enquiries; they reached Spark only because the
Webflow key lacked "Forms: read". Jonathan: "build into a flow to be
able to turn this into business ... so we can either get a share or
gain a verified subscription". Built:

1. One customer, one card. Enquiries from the same email are one card
   ("Ellie asked 6 spaces in Ho Chi Minh City"): Pass on to all sends
   each space its own enquiry (reply-to the customer, claim link or
   Verified line as before), and the customer gets ONE email listing the
   spaces (admin_enquiries_tell_nomad), not one each.
2. "Did you find a place?" Five to twelve days after passing on (only
   enquiries passed on from 21 Oct), the customer is emailed once with a
   button to nomadmaps.io/?found=<key>: the spaces they asked, "Still
   looking", "Somewhere else", a note. The answer is kept per enquiry
   (outcome booked / not_chosen / looking / elsewhere), the phone is
   told ("A customer booked", or "still looking ... Reply to their email
   to help"), and Enquiries shows "What customers told us" and bookings
   in the last 30 days. OFF until Leonie approves the wording: the
   switch and the full email are on the Enquiries tab ("See the email").
3. "We sent them N customers, M booked" on each space's Outreach card
   (admin_venue_customers), the strongest opening for a hello, and the
   evidence for Verified now and a booking share later (a decision for
   Jonathan and Leonie once bookings are on record).

## 22 Oct 2026: enquiry emails polished, previewed and editable (migration 194)

Jonathan, before passing Ellie's enquiries on: "make sure you get this
wording absolutely professional", "I need to see if they are styled or
not ... what a preview will look like", "the ability to update / edit
any of the details".

- New words for the email to the space ("New enquiry for <space> from
  Nomadwise": the customer's details laid out, their message, "To
  reply, simply answer this email", and a short "About your listing":
  claim it at no cost / Verified / add an enquiry address) and to the
  customer ("Your enquiry has been sent to ...", replies come straight
  to them, help if they do not hear back).
- Pass on (one space or all) now opens "Check before sending": every
  email shown exactly as it will arrive (the same styled template, in a
  frame), each with Edit for the address, subject and words. Nothing is
  sent until Send. Edited words are sent as written; untouched ones use
  the drafts. If a space fails and the customer's list was edited, the
  customer's email waits for a founder (the list would be wrong).
- One place builds each email (enquiry_space_email,
  enquiry_nomad_email); admin_enquiry_drafts and admin_email_preview
  serve the screen; admin_enquiry_pass_on and admin_enquiries_tell_nomad
  take the edited subject and words.

## 22 Oct 2026: retiring a page, confirm buttons

Leonie's concern (Retire looks like one click but has manual steps) was
already met: a retired card stays on Closed until both steps are
confirmed and Mark as complete is pressed. Jonathan asked for a button
to press for each step, like "Mark as added to the sitemap" for a new
page. The two tick boxes are now steps with a button each ("Mark as
redirected and published", "Mark as removed from the sitemap"); a
confirmed step turns green with Undo. The redirect itself stays manual:
Webflow's redirects API is for Enterprise sites only, so the sync's
attempt is refused and the card gives the two paths to copy.

## 22 Oct 2026: no advice in the customer's email (migration 195)

Jonathan: "I don't want us to be giving advice." The "your enquiry has
been sent" email now closes with "If you have any further questions,
simply reply to this email." instead of offering help comparing
options or finding a space.

## 22 Oct 2026: Pass on says what it does

Jonathan: "it looks like it will do an action that is irreversible".
The buttons are now "Review and send" / "Review and send to all", with
"Nothing is sent yet. Next you choose the addresses, then see every
email as it will arrive, and only Send sends them." under them, and the
two screens are titled "Step 1 of 2: who it goes to" and "Step 2 of 2:
check and send".

## 22 Oct 2026: standing rule for every admin action

Jonathan: "this should be echoed generally within the admin area". For
every button in Nomad Maps' admin, new or touched later:
1. Its name says what it does ("Review and send", not "Send", when it
   opens a review).
2. A short muted line beside anything with consequences says what will
   and will not happen ("Nothing is sent yet ...").
3. Multi-step flows are numbered ("Step 1 of 2 ...").
4. Only the last button acts, and says exactly what ("Send 7 emails");
   Cancel or Back always does nothing.
5. Anything sent out is previewed as it arrives, and editable.
6. Manual follow-ups get a confirm button each, green with Undo once
   confirmed; the item leaves the list only when all are confirmed.
7. Irreversible actions confirm first, naming the thing and the result.
(Also in the Nomadwise project: workflows/admin-ux-principles.md.)

## 22 Oct 2026: chosen chips always readable

A chosen email address in the Pass on box showed as a blank dark pill
(dark words on the dark chosen colour), "this has happened a few
times". Fixed at the root: the app's chip theme now turns a chip's
words white when it is chosen, so any chip that does not set its own
colours is readable. The one chip with a light chosen colour (the
reasons when an owner leaves Verified) keeps dark words explicitly.
Every chip in the admin was checked.

## 22 Oct 2026: Pass on shows links to find a space's details

Jonathan: when a space has no email, he wants one click to its Google
listing or website. Both Pass on steps (one space, or all of a
person's spaces) now show "Google listing", "Website" and "Instagram"
under each space's address box, where we have them. The Google link
searches Google Maps for the space's name and city, which opens its
listing (phone number, website, hours). Nothing is sent by these
links; they only open the page.

## 22 Oct 2026: email previews can be selected and clicked

Jonathan could not select words or click the link in the Step 2 email
preview: the preview was made untouchable so the page would scroll
over it. Now, with a mouse, the preview is live (select and copy
words, links open in a new tab) and the mouse wheel is handed on to
the page, so scrolling still works. On a phone or tablet it stays
untouchable, so a swipe always scrolls; use Edit there to see or copy
the words.

## 22 Oct 2026: enquiry emails read as a letter from the founder (migration 196)

Jonathan, on the Step 2 preview: "About your listing" should be
clearer, and what Nomadwise offers should look separate from the
customer's details; and a better sign-off. Now:
- "About your listing" is a light grey panel with a bold heading, and
  its link is a button ("Claim your page", "See Verified" or "Open
  your Owner account"). The plain-text version keeps the address.
- The sign-off is "Kind regards," then "Jonathan Heavens" in bold and
  "Co-founder, Nomadwise" (Nomadwise in red, linked). Kept short for
  now; links (website, email, Instagram) can be added later.
- Emails to the customer no longer say "FOR SPACES" or link to the
  Owner account. That includes "Did you find a place?".
Other owner emails look the same, except that a "Kind regards,
Jonathan, Nomadwise" sign-off gets the same styling.

## 22 Oct 2026: "straight to your email address" (migration 197)

Jonathan: the customer email now says "Their replies will come
straight to your email address" (was "this email address"), and for
one space "their reply will come straight to your email address".

## 22 Oct 2026: talking to owners while they are there (migration 198)

Jonathan: owners sign in or make changes (Sierra Cartel changed their
photos and he WhatsApped them by hand). He wants to be there for
questions in a natural, human way, but only when he sees they are
online and he is free; never promising to be always available.
Chosen (an "I'm available" switch was offered and left out):
- Online now. The Owner account says "still here" every minute while
  it is on screen. Chats shows "In their Owner account now" with a
  green dot, those owners first. The phones get one notice when an
  owner arrives (at most once in 6 hours per space); tapping it opens
  that space's chat.
- Say hello. In a chat, "Say hello" puts a first line in the box (one
  about their recent changes when they made some in the last two
  days). He edits it and presses Send; pressing again gives another.
- Our message pops up for them. If they are in their Owner account
  but not in Inbox & support, a small card shows the message with
  Reply and Later. Each message pops up once. If they never open it,
  the email still goes, as before.

## 22 Oct 2026: addresses and numbers added by hand reach Outreach (migration 199)

Jonathan, on Pass on (Step 1): an email address he types by hand and
sends to should be kept in the "CRM" for that listing, and the same
for phone numbers.
- Pass on now keeps the address it went to on the space's contact in
  Outreach (as well as on the space, as before). No contact yet: one
  is made. A different address already there: the new one becomes the
  main one and the old one goes in the notes, nothing is lost. An
  address another space's contact already has goes in the notes.
- Step 1 has a "Phone or WhatsApp (optional)" box under each space,
  with its own "Save to Outreach" button. It saves the number only;
  nothing is sent. A different number already there goes in the notes.

## 22 Oct 2026: the website chat asks for the best way to reach someone (migration 200)

Jonathan, on a test chat: the assistant only ever asked for an email.
People may prefer WhatsApp or another way. Now the assistant (and the
holding message) asks for "the best way to reach you: an email
address, or a WhatsApp number", and accepts either. A number is kept
on the chat (visitor_phone). In Chats the header shows it with an
Open WhatsApp button, and "Contact details" edits the email and the
number by hand. Replies are still emailed when they gave an email and
left the site; with only a number, Jonathan writes on WhatsApp himself.

## 22 Oct 2026: WhatsApp numbers open with one press (migration 201)

Jonathan: a visitor's WhatsApp number should be a button that opens
WhatsApp, whatever format they typed it in. WhatsApp links need the
country code. Open WhatsApp now reads "+44 7591 915767", "+44 (0)
7591 915767", "0044 7591 915767", "+44-7591-915767" and "+44 07591
915767" alike. A number with no country code ("07591 915767") asks
"Which country is this number from?", shows the number as it will be
saved, then opens WhatsApp and saves it fixed, so next time it is one
press. The assistant now writes numbers with + and the country code
when it knows the country, and asks for the country when it cannot
tell.

## 22 Oct 2026: reloading the control centre stays in the control centre

Jonathan: pressing the browser's reload in the admin took him to the
map, because the control centre opened from the map kept the map's
address (nomadmaps.io). The address now follows the screen: ?admin
for the control centre, ?admin=<tool>&menu for a tool beside the menu
(Chats, Outreach, Quality, Sequences...), so a reload opens the same
place. Plain ?admin=chats is still the phone's Chats on its own. Back
on the map, the address is the map's again.

## 22 Oct 2026: owner chats have Open and Done (migration 202)

Jonathan: on Chats, Owners, "an open and done, similar to website", so
it reads like an inbox of what is not closed, with the spaces that
have no messages yet still there but tucked away. Now:
- Open and Done chips above the list. Open shows owners in their
  Owner account now, then Waiting for you, then the other chats not
  marked done. "No messages yet (N)" is folded at the bottom; tap it
  to show them and write first.
- Mark done / Reopen in an open chat (a tick at the top on a phone).
  A new message from either side reopens it by itself.
- Searching looks through everything, done and not yet written to.

## 22 Oct 2026: Chats, Owners | Website as a switch with room above it

Jonathan: the Owners and Website buttons sat right on the header's
line. They are now a segmented switch (a light track, the chosen side
white) with space above it, so they read as the two inboxes and look
different from the Open / Done filters under them. Website's number
is a small red badge.

## 22 Oct 2026: Open chats and Closed chats

Jonathan: "instead of Done, it should be Open Chats, and Closed
Chats", so it is clear which chats may need something and which are
closed for now. On both tabs (Owners and Website) the filters read
"Open chats" and "Closed chats (N)", the button in a chat reads
"Close chat" / "Reopen chat", and the list heading is "Closed for
now". A new message still reopens a closed chat by itself.

## 22 Oct 2026: "Did you find a place?" previewed as it arrives (migration 203)

Jonathan: in Enquiries, the "Did you find a place?" dialog showed the
words as plain text; he wants to see the email as the customer gets
it. The words now live in one function (enquiry_followup_text) used by
the daily send and by admin_followup_preview, so the dialog shows the
real styled email (customer template, "Tell us where you went"
button) with example names. The sign-off now matches the other
customer emails: "Jonathan Heavens", "Co-founder, Nomadwise".

## 22 Oct 2026: Create pages moved to the control centre's top right

Jonathan: "Create on nomadwise.io" (Country, City and Area page,
Refresh from Webflow) is needed now and then, only from the control
centre, so it left the menu down the left. It is a "Create" button at
the top right of the control centre (an icon on a phone), with the
same four choices.

## 22 Oct 2026: no sign-in reminders for an owner already using the account (migration 204)

Jonathan, on Sequences: Sierra Cartel's new location (Indiranagar),
claimed with the same email, was in the sign-in reminder sequence,
though they use the Owner account every day. One email is one Owner
account holding all its spaces, so a space now counts as signed in
when its owner has signed in to, or opened, the account for any of
their other spaces. It shows under "Left or switched off". A new
location claimed with a different email still gets the reminders.

## 22 Oct 2026: Germany, not Deutschland (migration 205)

Pricing listed "Deutschland" as a country name not recognised: Cafe
AMANO (Berlin), added through the claim form, got its country from
Google in the language of the owner's browser, and its page address
became deutschland-berlin-cafe-amano. Fixed:
- The app asks Google for English (languageCode en) on every Places
  call, as the server's enrichment already did.
- Migration 205: the space's country is Germany (venue, claim,
  Outreach contact), and its address germany-berlin-cafe-amano.
- Webflow, with Jonathan's Go: the item's slug renamed and published.
  By hand: a 301 redirect from the old address, and the sitemap entry.

## 22 Oct 2026: a returning visitor starts a fresh chat (migration 206)

Jonathan, opening a blog article: the chat box still showed his old
conversation, which had been handed to a person, so "hello" got no
greeting. Now the box starts again ("Welcome back!") when the last
chat has been quiet for 12 hours, and the header has a "New chat"
button. The old chat stays in Nomad Maps; the new one is linked to it
(Chats shows "Returning visitor: earlier chat on 20 Oct (6 messages,
closed)") and starts with their email, number and name already known.
The phone notice says "A returning visitor started a chat".

## 22 Oct 2026: chat notices ring (migration 207)

Jonathan was unsure the phone notices arrive and wanted a sound. Chat
notices (website chats, owner chats, an owner in their Owner account)
go to ntfy with high priority: sound, vibration, shown on top. Chats
has a bell button that sends one test notice; if nothing arrives, the
ntfy app needs to be subscribed to the topic with notifications and
sound allowed.

## 22 Oct 2026: a new chat is the default (30 minutes)

Jonathan: "the default should be a new chat for users". Chosen: the
website chat starts again when the last chat has been quiet for 30
minutes (was 12 hours). Someone reading a few articles in a row keeps
the same chat; someone who comes back later gets "Welcome back!" and a
blank box. The old chat stays in Nomad Maps, linked to the new one. A
reply sent after they have gone reaches them through the contact
details the chat asks for (migration 200), not on the website.

## 22 Oct 2026: booking questions come to us (migration 208)

On Nomio Coworking Lounge's page the assistant told a visitor to use
Send an enquiry or the space's website, and linked to the page they
were already on. Jonathan: that should come to him. Now, when someone
wants to book, check availability, get a day pass or membership, asks
something the page does not answer, or wants to contact a place, the
assistant says: leave us a message about what you are looking for, or
your question, and the best way to reach you, and we will be in touch.
The chat is handed to Jonathan (his phone rings). Prices and hours on
the page it can still give. Someone who runs or looks after a space
gets the claim link instead. It never links to the page the visitor
is on.

## 23 Oct 2026: the follow-up email's last line (migration 209)

The "Did you find a place?" email said "If you are still looking,
reply to this email and I will help you find somewhere." Jonathan:
change it to "If you have any questions, simply reply to this email."
The same change on the ?found thank-you for "I am still looking" and
in the plain-text preview in Enquiries.

## 23 Oct 2026: Suggest a place (migration 210)

Jonathan: build a "Suggest a place" page. nomadmaps.io/suggest (or
?suggest, with &from=<nomadwise.io page>): a traveller gives a place's
name, cafe or coworking space, the city or area, and optionally the
country, a link (Google Maps, website or Instagram) and why they
recommend it. No account, no email. It goes on Candidates under "Asked
to be listed or suggested", after the old-form sign-ups, and is handled
like a sign-up: find on Google and queue, or "Not for the site". Next
up shows it; the phones get a notice. If a space with the same name is
already on the site the card says "Maybe already listed". Abuse guard:
blocked networks are ignored, 5 a day per address (a hash, not the
address), 60 a day in all, one card per name and city. The old
"Know an amazing spot?" link on the Country pages (removed 22 Oct) can
point here; the Webflow links are added only with Jonathan's go.

## 23 Oct 2026: choosing a Location other than Claude's options

Jonathan, on Sierra Cartel Coworking Space HRBR: after Ask Claude
"there should be a choose alternative, and the why this choice, as
well, so it learns from me overriding". The Ask Claude box now has a
"Something else" row under Claude's options: type a new Location, or
tap another Location in the list above. When the choice is none of
Claude's options the box says so ("You chose ..., not one of Claude's
options") above the reason field. The choice and reason are kept as
before (admin_location_ask_chosen, migration 169), and choices that
differ from Claude's first option go with every later question.

## 23 Oct 2026: Free and Plus on the claim page (CR-29, CR-23, CR-30)

From Leonie's notes after the 23 Oct meeting. The paid plan is called
Plus wherever owners see it (claim page, Owner account, Plan and
billing); the badge it brings is still "Verified by Nomadwise". The free
plan is called Free (Jonathan, 23 Oct; Starter was considered). Free:
"Claim your page and make it yours"; your page with your own photos and
description; your Owner account for hours, prices and contact details
(WiFi left out: owners do not edit it); found on Google and by AI
assistants; 2 free enquiries. "Free, always" and "no card, nothing to
pay, ever" are gone; one line says "Claiming is free". Plus: "Make the
most of Nomadwise"; Verified by Nomadwise badge, top positioning on your
region's page, promote your events and offers, unlimited enquiries
straight to your inbox, your Instagram and WhatsApp on your page, remove
ads from your page; "Monthly or yearly subscription, cancel any time".
Emails, outreach templates, the site chat and Stripe still say Verified
until Leonie has read the new words (every changed owner email goes to
her first).

## 23 Oct 2026: Copy claim link and Copy offer email removed (CR-11)

Leonie and Jonathan agreed to remove the "Sell Verified" buttons on the
Listing plan page: every message to a space goes through Outreach, where
it is logged on the space's card.

## 23 Oct 2026: "Managed by its owner" only after a claim (migration 211)

CR-25. The label showed on a page nobody had claimed: an owner email
typed in by hand on Listing plan was enough. Now it also needs an
approved claim for that space (free or paid), or a founder's "not a
test" in Outreach. Plus pages always count as managed, so they never
show "Claim this listing". The ten-minute job updates the pages.

## 23 Oct 2026: 2 free enquiries, then held for Plus (migration 212)

CR-31. Switched off until Leonie has read the two new emails. When on:
a claimed free page's first 2 enquiries in total go straight to the
space (enquiry address, else the owner's email) and the nomad is told;
from the 3rd, the enquiry is held, the owner is emailed that one is
waiting and that Plus brings it (Jonathan: "hold it for Plus"), and the
phones are told. Going on Plus sends everything held, and each nomad is
told. The founders see held enquiries under the pass-on list, with
"Move to pass on". Pages nobody claimed wait for a founder as before.
Counting starts when it is switched on. The Owner account shows "1 of 2
free enquiries left" with "Get unlimited enquiries".

## 23 Oct 2026: forms.app sign-ups email as a template (migration 213)

CR-19. Leonie's "we've been working on something new" email is the
Outreach template "forms.app sign-ups: we have been working on something
new". Two words changed for the owner email rules: "Owner account" for
"members area", and no "in the next few weeks".

## 23 Oct 2026: 2 free enquiries switched on (migration 215)

Leonie said yes to the two emails (softened by Jonathan, migration
214: Nomadwise Plus as the main point, "unlimited number of enquiries",
a link to see everything Plus includes, and nothing about enquiries
being kept back). Counting starts from this migration.

## 23 Oct 2026: Owner account, edit on the page (CR-22, step 1)

Leonie's idea, mockup approved 23 Oct. My listing is now the page as
travellers see it (main card and sidebar, as on nomadwise.io), with an
Edit button on each part: photos, tags, about, prices, opening hours,
links. Edit opens that part's form in place, in a red frame, with
Cancel (puts the part back as it was) and Save change (sends the
listing to Nomadwise for review, as Submit for review did). Under the
buttons: "Saving sends this to Nomadwise. It goes live once approved;
until then your page stays as it is." A part sent in this visit shows
"Waiting for Nomadwise approval". Edits are still kept as a draft as
they are typed. Buttons are 40px tall and never wrap. The name is not
editable here (it comes from Google; owners ask in Inbox & support).
Next steps: the locked Plus parts and the Get Plus window (step 2),
then promotions and events on the live page (step 3).

## 23 Oct 2026: Owner account, locked Plus parts (CR-22, step 2)

On a free page the Plus parts show in the page view greyed, with a lock:
the Verified badge (next to the place and country), Instagram and
WhatsApp (in the links, and in the links form), Promotions and events
(in the sidebar), and the advert in grey with a red Remove ad. Pressing
one opens the Get Plus window: a heading and line for what was pressed,
"Everything in Free, plus:" with the six Plus lines, "Plus: about the
price of a day pass a month / Monthly or yearly subscription, cancel any
time", "Nothing is charged until you confirm", and Not now / See the
Plus plan (opens Plan & billing). "Get unlimited enquiries" under the
free enquiries left opens it too. Every page shows Send an enquiry. A
Plus page shows the Verified by Nomadwise badge, its Instagram and
WhatsApp, its Promotions and events with Edit (Your message tab), and no
advert. The Instagram check on saving applies to Plus pages only.

## 23 Oct 2026: Owner account on a phone

Jonathan asked for the phone layout to be better. Pressing Edit now
scrolls the part's form into view (it could open below the screen).
Photos in the photos form sit two across on a phone, not one long
column. The red frame has a little less padding on a phone, so the
fields keep their width. "Send my changes" goes under the words of the
banner on a phone instead of squeezing them into a narrow column.

## 24 Oct 2026: Plus in the emails, Outreach templates and site chat

CR-30. The paid plan is called Nomadwise Plus in the owner emails, the
Outreach templates and the chat on nomadwise.io, in the words Leonie
checked on the CR-30 card. "Verified" stays only as the badge name,
"Verified by Nomadwise". Only wording changed; who gets which email,
and when, is the same. Outreach templates reworded by hand that still
say Verified are listed in the build log for changing in Outreach.

## 24 Oct 2026: Owner account photos: drag to reorder, ask before removing

Jonathan asked for photos to be draggable in the photos form. On a
laptop a photo is dragged straight away; on a phone or tablet it is
press and hold first, so the page still scrolls under a finger. The
slot it will land on gets a red outline. The star (make main) stays.
The bin now asks "Remove this photo?" with Keep photo and Remove photo.

## 24 Oct 2026: Owner account, Jonathan's review of the new My listing

- The map is the real Google map (Google's free embed, by the space's
  name and area), as on the live page. Away from the web it stays drawn.
- "Where enquiries go" has its own small card under Send an enquiry,
  with Change, instead of a field at the end of the links form.
- Tags: the six page tags owners could not set (Swimming Pool, No
  Traffic Noise, Low Background Music, Instagramable, Vegan Friendly,
  Pass Required) are columns now (migration 218); the website push
  reads them from the pages and writes an owner's approved change.
- Prices: a list with any number of prices (kind, name, price, "from",
  a note). Saving sends each change to Price check (product_changes,
  source owner); it goes on the page when a founder presses Go. The
  old day, week and month boxes are gone (their values start the list
  when a page has no prices yet).
- Your message: counters show only near the limit; the button label
  and its link sit together with a line each saying what they do.
- Build next is a small note from Nomadwise under the menu, with an X.
- Plan & billing: no email link that opens a mail app; "Message us
  about billing" opens Inbox & support.

## 24 Oct 2026: Owner account tags drawn like the live page

Jonathan: the tags should look as they do on nomadwise.io. They are
now white tags with the same icons (the page's tag snippet picks an
icon by the tag's words), in the order of the template's tag list,
with "Edit tags" as a dashed tag where the page has "Add a tag".
Laptop Friendly, No Traffic Noise and Pass Required are not in the
page's tag list, so they are not shown or offered to owners (their
columns stay, and the website push keeps them as the pages have them).

## 24 Oct 2026: My listing closer to the live page

- "Where enquiries go" is not on the page any more (the live page does
  not show it): it sits at the top of Inbox & support and under
  "Signed in as" in the menu, and Change opens a small window.
- The page shows "Managed by its owner", as the live page does.
- The round link buttons use nomadwise.io's own icons (link, map pin,
  Instagram, WhatsApp, from the Webflow CDN); on a free page Instagram
  and WhatsApp are the same icons greyed. (Flutter has no WhatsApp icon:
  Icons.whatsapp broke the 24 Oct 13:21 build.)
- "See what Plus adds" and the other Plus links use the site's red.
- "Get unlimited enquiries" has room around it, so its hover shade
  fits.
- The map on My listing takes no clicks. As a live frame it sat above
  the app and took the mouse (its hand cursor) from the Get Plus window
  and other windows opened over it.
- Prices and Your message: the "Kind" box is called "Type".
- Prices are quicker to fill in (Jonathan): no type to choose for each
  price. Prices sit in the page's groups (Coworking passes, Meeting
  rooms, Private offices, Other); one tap adds the usual ones (Day,
  Week and Month pass, Hot desk, Dedicated desk, Meeting room, Private
  office, Monitor rental, Locker, Virtual office) in the right group
  with the cursor in the price; "Something else" is filed by its name.
  Each price is one line (name, price, From), with a menu to add a
  note, move it to another group or remove it.

## 24 Oct 2026: Promotions and events on the live page (CR-22 step 3)

A Plus page's own event or offer (Owner account, Your message) shows in
the sidebar of its nomadwise.io page as a white "Promotions and events"
card: a small red type tag, the headline, the text and an outlined red
button with an arrow. It is drawn by the site footer snippet into the
advert slot, on Plus pages only (the plus-marker), so a free page never
shows one. The Owner account draws the same card, so the owner sees
what nomads see. Replaces the earlier teal "From <space>" card.
- Tidier for the narrow sidebar (Jonathan): a small grey "PROMOTIONS
  AND EVENTS" label instead of a big heading, slightly smaller text,
  and a full-width outlined button. On a phone (no sidebar) the card
  sits after the booking buttons, above Overview. The Owner account
  matches. On phones the Verified badge keeps to one line and "Managed
  by its owner" is only as wide as its words.
- The small page preview beside Your message and Plan & billing draws
  the tags like the live page too (white, with icons; suggestions
  dashed), not the old grey ones.
- "Enquiries go to" under the menu says "the email you sign in with"
  when no address is known, instead of being blank.

## 24 Oct 2026: Free and Plus (migration 219)

Jonathan: the two plans are Free and Plus; "Nomadwise Plus" only where
the full name introduces the plan. Migration 219 shortens it to "Plus"
in the emails where the reader already knows it (payment received,
Plus approved text, Plus ended, page live, Plus page with no enquiry
address, claim page message, site chat, "choose Free or Plus"). The
full name stays in the Plus approved subject, the free claim approved
paragraph, the claim reminder, the free-enquiry line, the "See
Nomadwise Plus" button and first mentions in Outreach and the chat.

## 24 Oct 2026: Website badges in the Owner account menu (CR-26, placeholder)

Jonathan: badges for an owner's own website get their own place in the
Owner account, "Website badges", right below Plan & billing. Until the
designs are agreed with Leonie, it opens a short card marked "Coming
very soon" that says what it will be (a badge to copy onto their site,
or to download for Instagram and Facebook). To owners the badge is
about credibility; that it links back to nomadwise.io is internal and
never said to spaces.

## 25 Oct 2026: The Region rule for towns near a bigger city (migration 220)

Jonathan, deciding Unterschleissheim (near Munich) and Richmond Hill
(near Toronto): a town gets its own Region when people search for
coworking there by name, or when it is a city of its own (roughly
100,000 people or more). Otherwise it goes under the nearest big
city's Region, with the town as a Location of that Region.
- Unterschleissheim: about 29,000 people, 16 km from Munich, no
  searches for coworking there: Munich, Location Unterschleissheim.
- Richmond Hill: about 200,000 people, about 150 searches a month in
  Canada: a Region of its own.

Which Region? now carries the rule: a space within 25 km of a Region
but in another town gets "Its own Region, or <Region>? Check the rule
below" instead of a plain suggestion; the screen shows the rule and a
link to the searches for "coworking <town>" in Ahrefs. Ask Claude is
given the rule and both decisions as examples, and says which town to
add as a Location when it files a town under a bigger city.

## 25 Oct 2026: Spaces 2.0, step 1: a tidier Outreach

Jonathan's Spaces 2.0 plan (made with ChatGPT, 25 Oct): the admin
becomes "Spaces" (coworking, cafes, coliving) with Overview, Listings,
Outreach, Claims and Analytics, built in small steps without losing
any data. Step 1, Outreach only:
- The stages worked through every day stay in view: New, Contacted,
  Replied, Claimed, Plus, All. Not now, Declined and Unsubscribed (when
  they have spaces), Set up by us, Tests and Not for outreach sit
  behind "More" with their total. They were already left out of the
  lists and numbers; only their buttons moved.
- "Verified" as a plan reads "Plus" throughout Outreach (the stage key
  stays 'verified'; the badge is still "Verified by Nomadwise").
- Outreach remembers the group and stage last chosen, on that device.

## 25 Oct 2026: "Find it on Google" tells branches apart, and fits a phone

Jonathan, picking Shloka Coworking (two branches in Ahmedabad) on his
phone: the box listed both without saying which matched the sign-up,
and its buttons were stacked awkwardly.
- Results come from a Google text search, so each shows its full
  street address (falls back to the lighter autocomplete when nothing
  is found).
- When the sign-up gave an address, Google places it, every result
  says how far it is from there, the nearest come first, and one
  within 1.5 km (and clearly nearest) is marked "Matches their sign-up
  address". The picked place shows the same.
- On a phone (narrower than 600 px) it opens as a panel from the
  bottom, clear of the keyboard, with full-width buttons: "Yes, queue
  it" first, then "Not this one", then Cancel. Wide screens keep the
  dialog.
- Cost: two Text Search calls per opening instead of one autocomplete,
  counted by the Google meter like every other call.

## 25 Oct 2026: Saying hello to the spaces we put on the site (migration 221)

Jonathan: once we have put a space on nomadwise.io that did not ask,
tell them it is there and that claiming it is free, to get more
owners trying the Owner account. Keep the one soft line about Plus
("if you don't ask you don't get", but awareness, soft sell). Where
there is no email, WhatsApp is fine as long as what was sent is
recorded.
- Next up: "Say hello to <space>" for pages put live in the last 60
  days whose space has not heard from us (no message either way, no
  owner, not a test, not set aside). It opens Outreach, where the New
  pages card lists them.
- The email hello (invite_new_page) is unchanged.
- New WhatsApp hello (invite_new_page_wa), also used for Instagram
  and Facebook: offered for a space we have not written to. Sent by
  hand from the phone; "I sent it" keeps the words on the space's card.

## 25 Oct 2026: "Make contact", and the GDPR business check (migration 222)

Jonathan: "Say hello" reads "Make contact" (best in class, not
casual), and "with gdpr we always check if its a business or not".
- Next up: "Make contact: <space>". The Control centre's To do line
  gets "N spaces to make contact with", the last step of adding a
  space we found ourselves; it opens Outreach. Approving a page now
  says it will show in Next up once live.
- Outreach card, for a line that has not written to us: "Business
  address" (green) when the email is on the space's own website
  domain or was checked; "Check it is a business" (amber) for any
  other address, free-mail ones included; "Personal address: no
  email" (red) when checked and not a business's. A first email to an
  amber address asks "Is this a business address?" first and keeps
  the answer, who and when (outreach_business_checks); a red one is
  not emailed. Replies to people who wrote to us are not affected.
- The first-contact templates are named "First contact: a new page of
  ours (email)" and "(WhatsApp)".

## 25 Oct 2026: Typing a new Location on a phone

Jonathan, on his phone: tapping "Something else" on the Location map
went straight back to the map. The keyboard made the window short
enough to switch the page to its other layout, which rebuilt it
without the typed box. The layout is now chosen by the tallest height
seen at that width (the keyboard never switches it), and with the
keyboard up the list under the map gets more of the room.

## 25 Oct 2026: Edit contact saves from inside the form (migration 223)

Jonathan added an email and a WhatsApp number to a new page's line, pressed
Save, saw nothing happen, and found the fields empty when he looked again.
Save now saves from inside the form. When it works, the form closes and
"Saved: <space>" shows. When the database says no, the form stays open with
everything still typed in it and the reason in plain words above the buttons.
Back only closes the form while nothing is being saved. In the database:
- An email already on another line is refused by name ("already on another
  line in Outreach: <space> (<city>)"). One line per address stays the rule.
- An email that is not an address is refused before anything is written.
- The space on the map is looked up again only when the name or city really
  changed. Before, every save looked it up again, which could move a line to
  another branch with the same name.

## 25 Oct 2026: a new page can be published sooner (migration 224)

Jonathan: "this takes too long to make it so I can publish a new space".
The draft check only ran on the run after the one that made the draft, and
nothing reliably started that run, so a draft could sit at "Checking" for
hours. Now:
- The run that makes the draft checks it straight away (one retry after
  20 seconds if Webflow is still taking the photos in).
- Publish on nomadwise.io can be pressed before the check shows. The run
  always checks first and only puts a clean draft live. Publish stays off
  only when a check found a problem.
- Pressing Publish always starts the run (migration 224; migration 76 had
  left it to the one-minute throttle).
- A draft waiting on a fix shows "Publishes once the above is fixed" and a
  Check again button for after the fix in Webflow.

## 25 Oct 2026: no hello to a space that has claimed

Jonathan, on Dadai (claimed and already in its Owner account): "hasn't this
already been sent out". It had: the claim emails go out by themselves when a
space claims and when we approve the claim (and the page-live email when an
owned page goes live). In Outreach, New pages, a claimed space no longer
shows "Write the hello" or "Add an address"; its line says the emails went
out by themselves, and a quiet "Write to them" is left for a personal note.

## 25 Oct 2026: "Did you mean ...?" under email boxes

A new owner typed dadaicafe.con; the confirmation email bounced and nobody
would have known. Every email box people type into now shows a gentle hint
when the address looks mistyped: "Did you mean x@dadaicafe.com? Use it".
It never blocks; the address can be sent as typed. It catches endings that
do not exist (.con, .cpm, .nte, .ogr and similar) and common providers a
keystroke or two off (gmial.com, hotmail.co, outlok.com). Real look-alikes
(email.com, gmx.at, hotmail.be, outlook.it) are left alone. Shown on: the
claim form (both emails), map sign-in, Owner account sign-in and its
enquiry email, the enquiry form, both update forms, and Outreach Edit
contact (widgets/email_typo_hint.dart).

## 25 Oct 2026: Outreach as To do / Waiting / Done (migration 225)

Jonathan: "I'm really wanting to simplify so i can understand clearly what
action to take", "make as if we're a fully funded startup, with a premium
setup". Outreach now opens on To do: one list, most urgent first (they wrote
to us; they showed interest; new pages to contact; new pages that need an
address; set up by us, not claimed), each line with one button that says what
to do (Reply, Follow up, Make contact, Add address, Write to them) and
WhatsApp beside it. Waiting holds lines where we wrote and the next move is
theirs, with the date to follow up. Done holds claimed, Plus, said no, put
aside, not for outreach and unsubscribed, each section opened on a tap.
Everything is the old screen: the numbers and every list.
- The write button on a card says Reply only when they wrote last; otherwise
  Make contact (nobody wrote yet) or Follow up (we wrote last).
- "Not now" is gone. Remove... asks why: no way to reach them (WhatsApp is
  offered first), already in touch on another line (the two lines are
  joined), not a fit (closed, chain head office, duplicate page, other), or
  they said no. The reason is kept (space_contacts.aside_reason), nothing is
  sent, and Bring back on Done undoes it, topic included.
- admin_outreach_join refuses two lines for different spaces on the map.

## 26 Oct 2026: Facebook pages as a space's website

Jonathan, on a claim for a Bangkok cafe whose website is its Facebook page:
"Need to factor in Facebook". A claim card no longer compares the email
domain with a social page (it said "does not match web.facebook.com"); it
says the website is a Facebook page and that a message there settles the
claim, since only the business answers from its own page. The card offers
Facebook and "Message on Facebook" (the question is copied, then the page's
Messenger opens). The ownership line counts Facebook as a way to confirm,
including when Google lists the Facebook page as the website. In Outreach
To do, a space whose website is a Facebook page gets a Facebook button.
- Every claim card also has "Copy message": the same check question, ready
  to paste into Instagram, LINE or anywhere else (Jonathan, 26 Oct 2026: "I
  just needed to manually write this message").

## 26 Oct 2026: one button style across Outreach's dialogs

Jonathan, on the write dialog ("My own inbox" a tall box, "Send from here" a
pill): "Styling to be consistent". The control-centre button style now sits
above the whole Outreach screen, so its dialogs (write, remove, join, edit)
use it too, and the two send buttons on a phone are the same height.

## 26 Oct 2026: "My own inbox" on the iPhone stays with Apple Mail

The designed email (button, spacing, signature) pastes perfectly into Apple
Mail on the iPhone, but Spark on the iPhone strips it (no paragraph spacing,
the button as blue words on a red patch, its own signature added). So the
designed copy stays as it is, and the fix is on the phone: Apple Mail stays
the default mail app, with hello@nomadwise.io added to it as an account, so
"My own inbox" opens in Apple Mail and hello@ can be picked as the sender.

## 26 Oct 2026: the email's page link and an outlined button (migration 226)

Two touches to the designed email, for Postmark sends and the "My own inbox"
copy alike. "X is already on nomadwise.io: https://www.nomadwise.io/..."
showed as "nomadwise.io: nomadwise.io/coworking/..." (Jonathan: "it's
repeating"); the page address now sits behind the word "nomadwise.io", same
words, and the plain-text part keeps the full address. "Claim your page" is
an outlined button (red frame, red words), because Gmail's dark mode turned
the white words on the filled button dark.

## 27 Oct 2026: forms scroll from anywhere in the window

Leonie, on "Suggest an update" on a laptop: the page only scrolled with the
pointer over the text, not the grey space either side. The scrolling list now
spans the whole window and the column is kept by side padding, on the update
page and the enquiry page alike.

## 27 Oct 2026: shorter page slugs

Arvian went live at /coworking/india-jaipur-arvian-workspaces-virtual-office-coworking-space-in-mansarovar-jaipur
(82 characters): the slug took the whole Google name, tagline and all.
A new page's slug is now country-region and the name before any tagline
(" - ", " | ", " · ", ": "), the Region dropped from the end when the name
repeats it, and trimmed word by word to 60 characters at most
(india-jaipur-arvian-workspaces). The app's preview and the sync use the
same rule. A proposal already made with a longer slug is redone. Any slug
over 60 characters shows an amber "Long slug" line on the card and in the
Approve box. Pages already live keep their slug.

## 28 Oct 2026: the paid plan is called Premium (migration 227)

Jonathan, after the research in the project doc
listings/2026-10-28-paid-plan-name.md: "lets update everything to premium".
Paid listings in this market are mostly called Premium (Tripadvisor,
European Coffee Trip, directory software); a bare "Plus" says less.
The plans are Free and Premium; "Nomadwise Premium" where it introduces the
plan. The badge stays "Verified by Nomadwise", and the plan's key in the
data stays 'verified', so nothing about who pays or what they get changes.

- App: every "Plus" the owner, claimer or founder reads is now "Premium"
  (claim page, Owner account, Plan & billing, Outreach, New pages).
  "Everything in Free, plus:" keeps its small "plus".
- Database (migration 227): every function whose text says "Plus" is
  re-created from its live version with that one word swapped (owner
  emails, the red button "See Nomadwise Premium", claim page message,
  plan ended, page live, held enquiries, the site chat), and the same
  swap in the Outreach templates. Emails already sent are left as sent.
- nomadwise.io: no visible "Plus" on the pages; the hidden .plus-marker
  class in the custom code is a technical name and stays.
- Stripe: the product name shown at checkout is changed by hand in the
  Stripe dashboard.
A later migration copied from a pre-227 file would bring "Plus" back:
copy functions from their live version instead.

## 28 Oct 2026: motion rules, and "Reduce motion" honoured

Jonathan shared a set of motion rules (short, ease out, no bounce, grow from
what opened it, honour reduced motion, never animate layout). The app already
used ease-out curves only and no springs. Changed:
- Reduce motion: a person who turned on "Reduce motion" on their phone or
  computer now sees things simply appear, with no slide, grow or glide
  (Flutter's own setting, and the browser's prefers-reduced-motion on the web).
  One place for it: widgets/motion.dart (Motion.of, Motion.scrollTo,
  Motion.toPage).
- Shorter: the bars in Owner insights (500ms to 220ms), the photo arrows on a
  space (300ms to 220ms), the owner's message card, the Owner account's
  scroll to a part and the owner question card (250-260ms to 220ms).
New animations use Motion.of(context, ...) and stay under 250ms.

## 29 Oct 2026: the second sign-in reminder, reworded (migration 228)

Jonathan did not like "This is the last reminder we send." in the second
reminder to an owner who claimed but never signed in. The body now reads:
"Just checking in on <space>. It looks like you haven't had a chance to sign
in to your Owner account yet. If something got in the way, reply to this email
and I will sort it out. Once you are in, you can keep your hours, prices and
contact details up to date, and add your own photos and description, so
nomads see <space> at its best." Subject, button and timing unchanged.

## 29 Oct 2026: an old message is history, not "They wrote to us"

Ofis Voyvoda (set up by us, Premium) wrote once in Sep 2024 and it was dealt
with then, yet Outreach put it under "They wrote to us" with Reply. On a space
we set up, a message older than 60 days now counts as history: the line sits
under "Set up by us, not claimed" ("Set up by us; last heard from them on
5 Sep 2024. Tell them about their Owner account."), and its button opens the
template "Owner account: a space we know". Dates from another year now show
the year.
For the six spaces we put on Premium ourselves (DEOS, Monday, Neighbors and
Nomads, Nomio, Ofis Voyvoda, SOKKOOL), the button opens a new template
(migration 229), "Owner account: a space we know, already on Premium", which
tells them they already have Premium instead of offering it.

## 30 Oct 2026: "Ask for more details" on an enquiry (migration 230)

An enquiry for Fora, 22 Manchester Square said only "Tuesday 3": too little to
pass on. Each enquiry's More menu now has "Ask for more details...": it shows a
short email to the nomad (day or dates, how many people, what they need), opens
it in our own email or copies it, and "I sent it" notes that we asked
(enquiries.asked_at). The enquiry stays in the list with "You asked ... for more
details on <date>" until they answer; their answer is added in Review and send
and passed on. "Not asked after all" takes the note back. Nothing is sent from
Nomad Maps.

On nomadwise.io, the enquiry pop-up's message box now asks "When do you need it,
for how many people, and what for?" and will not send under 20 characters
(site script EnquiryDetails, coworking pages only).

## 30 Oct 2026: a pricing page for spaces (migration 231)

nomadmaps.io/pricing (also ?pricing): Free and Premium for anyone, before
claiming. It asks "Where is your space?" first (a country dropdown you can type
into) and shows the Premium price only once a country is chosen: Jonathan did
not want it guessed from the device, as a VPN or a travelling owner would see
the wrong price. Prices come from pricing_for(), as on the claim page, so they
always match checkout; the list of countries from pricing_country_list()
(migration 231). Built on the six pricing-table rules Jonathan shared: the
price speaks first; more room between the plans than inside them; Premium is
the one to pick (red border, the MAKE THE MOST OF NOMADWISE pill, the only filled
button); it sits raised; Yearly comes first with "2 months free" and the twelve
monthly payments struck through; the price changes in place when the country,
period or currency changes. On a phone Premium comes first. Both buttons open
the claim page with the plan, and for Premium the period and currency, already
chosen (ClaimScreen plan/period/currency, also &plan= &period= &currency=). The
plan lists are now shared by the claim page and the pricing page
(planFreeGets, planPremiumAdds in widgets/pricing_picker.dart).
On a laptop the pricing page now fits without scrolling (Jonathan, 30 Oct:
"it would be good if it could all fit in top fold"): a shorter heading, the
country picker and Monthly / Yearly on one line, tighter cards. The
"nomadwise.io" name at the top is one colour (the .io is no longer red).

## 30 Oct 2026: Get Premium is a path of its own

Jonathan: someone who pressed Get Premium on the pricing page should not be
shown Free again ("this could steer them away"). From Get Premium, the claim
page shows only Premium: "Your plan: Premium" under the search on steps one and
two, and the Premium card alone with its price and pay button on the last step.
A quiet "Prefer to claim for free?" link under it brings both plans back, so it
is never a dead end. On that path the optional website, Instagram and note are
folded behind "Add your website, Instagram or a note (optional)". The phone
number stays required (Jonathan: "lets make it compulsory and see"). Get Free
from the pricing page keeps both plans, as before.
In Outreach, a space whose claim page was opened this way says "after choosing
Premium on the pricing page" (from=pricing_premium; pricing_free for Free), so
these warm leads stand out under "They showed interest".

## 30 Oct 2026: places that are not countries, on the pricing page (migration 232)

Jonathan: "Madeira isn't in the list. There might be specific places which even
though they are not countries, they might be searched for". The pricing page
dropdown now also lists places owners think of as home, shown with their
country and priced as it: "Madeira (Portugal)", "Bali (Indonesia)",
"Tenerife (Spain)", "Dubai (United Arab Emirates)", "England (United Kingdom)".
Typing "made" finds Madeira; typing "portugal" shows Portugal, Madeira and the
Azores. The list is the pricing_aliases rows that have a label (new column):
Madeira, Azores; Canary Islands, Tenerife, Gran Canaria, Lanzarote,
Fuerteventura, Balearic Islands, Mallorca, Ibiza, Menorca; Sicily, Sardinia;
Corsica; Crete; Gozo; England, Scotland, Wales, Northern Ireland; Dubai;
Zanzibar; Goa; Bali, Lombok; Phuket, Koh Samui, Koh Phangan; Langkawi;
Siargao; Tasmania; Hawaii; Mexico City. Spellings with no label (usa, holland,
viet nam, majorca) stay out of the list and only help pricing_for() read what
people type. To add a place later: one row in pricing_aliases with alias in
lower case, the country code and a label.

## 30 Oct 2026: find your space first, then the pricing page (migration 233)

Jonathan: "for the pricing page, the only thing that it shows to begin with, is
to find your space. so they maintain curiosity", then "find your space, or if
claiming a space, and then it presents the pricing page, all above the fold".
The claim page and nomadmaps.io/pricing are now one flow:
1. Find your space: the search and "My space isn't here, add it", nothing
   else. A link from a space's own page (?claim=<slug>) skips this step.
2. The pricing page for that space: its name and where it is (with Change),
   Monthly / Yearly and the currency, then Free and Premium side by side
   (Premium first on a phone) with the price for the space's country. Fits a
   laptop screen. The country dropdown is gone: the space says where it is.
   (The places list from migration 232 still helps pricing_for() read a
   space's country, such as Madeira.)
3. Your details, with "Your plan: Premium, EUR 99 a year" and Change plan at
   the top. The last button is "Continue to payment" (Premium) or "Claim my
   page" (Free).
Removed: the Premium-only path and "Prefer to claim for free?" (both plans are
on step two now), the plan overview under the search, and the old step three.
From the pricing link the "someone opened the claim page" ping waits until a
space is found, so plain visits to the pricing page do not ring the phone;
Outreach then says "from the pricing page". Back from Stripe lands on step two
with "Nothing was charged". The step names in the events are now 'plans' and
'details'; migration 233 and the Claim journeys view read both the old and the
new names (2 = saw the plans, 3 = chose a plan). Plan cards shared in
widgets/pricing_plans.dart. The page header has "Sign in to your Owner
account", as the pricing page had.
On Your details the plan line just says "Your plan: Premium, EUR 39 a year",
with no "Change plan" button (Jonathan: it was the first thing he saw after
choosing Premium). The back arrow goes back to the plans.
The browser's Back button now goes to the step before, as the arrow does,
instead of leaving the page (Jonathan, 30 Oct: Back on Your details took him to
nomadwise.io; "we will lose customers if this happens"). Only on step one does
Back leave the page. (PopScope on the claim page.)
Tested live: the first Back worked, the second left the site. Chrome skips
history entries a page adds without a tap, and the app framework's own entry is
added that way. So each step forward now adds its own browser history entry
while the visitor taps (ua.pushStep), and Back and Forward move through the
steps: Your details, the plans, Find your space, then off the page. The arrow
on the page uses the same history, so the two never disagree.

## 30 Oct 2026: nomadmaps.io/spaces forwards to the pricing page

The old spaces page ("Verified for 99 EUR a year", "a place above every free
listing in your city and area") was still reachable: from the map's menu ("Own
a space?"), from old emails (migration 83's "See how Verified works" button,
long since replaced) and from search engines. It now forwards to
nomadmaps.io/pricing (find your space, then Free and Premium for its country),
marked noindex with the pricing page as canonical. The map menu links to
/pricing directly.

## 1 Nov 2026: Google's "GoogleOther" crawler no longer rings the phone

Jonathan asked about two "Claim page opened" notices at night, from blog pages,
"looking from United States". Neither visit shows in PostHog, and the claim
page's own record (claim_visits) has the user agent "... (compatible;
GoogleOther)": Google's crawler following the "List your business" link, not a
person. 23 of 81 claim page openings in the last 14 days were crawlers like
this. The bot check (Analytics.isBot) looked for "bot" in the name, which
GoogleOther does not have. It now also knows GoogleOther,
Google-InspectionTool, Google-Extended and any "(compatible;" crawler, so
these visits send no events and no phone notice.

## 2 Nov 2026: Leonie's CR-22 review of the Owner account preview

- No "Managed by its owner" mark in the Owner account preview: it was dropped
  from the live page on 26 Oct (CR-25), so the preview matches.
- "Request change" beside the location and WiFi line under the page title, in
  the same style as Edit. Owners do not edit WiFi speed, location or name; the
  button opens a short form (WiFi speed / Location / Name and a note) that
  arrives in Inbox & support as "Change request (WiFi speed): ...". The grey
  line under it says WiFi speed is checked by Nomadwise.
- Free pages show the real partner advert in the preview, in full colour, with
  Remove ad, instead of a grey box (Leonie: a grey box gives no reason to remove
  it). The banner is the one the live page shows first (Webflow Ad
  Visibilities, lowest Order): Ubigi Asia for Indonesia, Thailand, Japan and
  Vietnam; Ubigi Europe for Portugal and the UK; Ubigi Spain for Spain; else
  SafetyWing. If the image cannot load, the old grey box shows.
- The "Your message" tab is now "Promotions and events", the same name as the
  card on the live page and in My listing.
- Still open (Webflow): "Send an enquiry" is hidden on every live listing page,
  Premium ones included, by the button's show/hide rule in the Designer. To fix
  there with Jonathan's go.

## 2 Nov 2026: "Premium" in the Control centre too

Jonathan: the Money card still said "6 Verified". The admin now says Premium
for the paid plan everywhere it means the plan: the Money card (Premium,
"none of the Premium yet", "Premium listings pay nothing"), the Owners
section's note, filter and pills, the claim and approval buttons ("Approve,
make it Premium"), the confirmations and the Listing plan switch. Kept: the
badge name "Verified by Nomadwise", "Verified in the app" (a checked space),
and the Webflow switch that is still called "Verified".

## 2 Nov 2026: Outreach replies log themselves, and other CR-17 changes (migration 234)

- Replies log themselves. When a space in Outreach emails hello@ (its
  address is the box's email), the email goes on its box as "They wrote"
  and the box moves to Replied, the same as pressing "They replied". The
  phones are told, once an hour per space. Out-of-office answers and our
  own addresses are left out. This needs a forwarding rule in the hello@
  mailbox that sends its mail to the Postmark inbound address. A space
  writing from a different address than the one on its box is not
  matched. Emails from anybody else are no longer kept beyond the sender
  and subject (7 days).
- Next up shows "Answer <space>" when a box has been in Replied for two
  days or more. Answering from Outreach, or pressing "I sent it" after
  answering by email, takes it off.
- Chats: our own message can be edited or deleted until it is emailed to
  the owner or read by them. It is emailed a minute or two after the last
  message, so the window is short.
- The "changes are live" email no longer has the "Your page: <link>" line
  (the See my page button does that job), and "Owner account" is the link
  itself instead of a long web address. Emails can now have links in words,
  written [words](https://...); the plain-text copy shows "words (link)".

## 2 Nov 2026: Outreach boxes can be given to Jonathan or Leonie (migration 235)

Leonie: each space's box can be assigned, so we can see who is dealing with
which and hand one over. In a box's three dots: "Assign to Jonathan",
"Assign to Leonie", or "Unassign". The name shows as a small chip on the box,
on To do, Waiting, Done and Everything. A "Showing:" row at the top picks
Everyone's, Jonathan's, Leonie's or Nobody's yet. The choice is kept on each
device, so each of us opens on our own. We both sign in with the same
account, so the name is picked from the list, not read from the sign-in.
Nobody is told when a box is given to them. The numbers on the tabs follow
the "Showing" choice; the stage counts on Everything do not.

## 2 Nov 2026: Every enquiry for a space is remembered on its Outreach box (migration 236)

Leonie, on Immy's enquiry for Fora (22 Manchester Square): we asked Immy for
more details, heard nothing, and so never passed it on. She asked for a way
to keep that, so it comes up when we write to the space. Now each Outreach
box shows how many people asked about the space through Nomadwise, how many
of those were passed on, how many booked, and when the last one came ("2
people asked about them through Nomadwise · none passed on to them · last 29
Oct"), in gold when none were passed on and green when some were. The same
words are added to the space's line on To do and Waiting. A space that gets
an enquiry and has no Outreach box gets one (unclaimed spaces only), so it is
there when we come to write; the three such spaces, Fora among them, were
added now.

## 3 Nov 2026: coworking mail goes from spaces@nomadwise.io (migration 237, CR-34)

spaces@nomadwise.io is now its own mailbox, shared by Jonathan and Leonie in
Spark. Everything on the coworking side comes from it and is copied to it:
owner emails (claims, approvals, changes live, sign-in reminders, chats),
Outreach emails to spaces, enquiries to spaces, and the emails to nomads about
their enquiry. The sender shows as "Nomadwise Spaces <spaces@nomadwise.io>"
(Jonathan: neutral, so either of us can answer). hello@ stays for everything
else: the nomadwise.io website chat, partners and general mail, and the app's
terms page. The app's words ("Questions: spaces@nomadwise.io", the claim page,
the Owner account, Outreach's help) say spaces@. The Webflow sync's default
enquiry address is spaces@. Outside the code: spaces@ forwards a copy of its
mail to the Postmark inbound address (as hello@ does, and hello@ keeps doing
so for older threads), and the Supabase sign-in email's sender is set to
spaces@ in the Supabase dashboard.

## 3 Nov 2026: the website chat on spaces@ too (migration 238)

Jonathan: the nomadwise.io website chat belongs with spaces@ as well. Its
emails to visitors already come from "Nomadwise Spaces <spaces@nomadwise.io>"
since migration 237 (they go through send_owner_email); its two "the chat is
busy, please email ..." messages now say spaces@ too. hello@ is left for
partners and general mail.

## 3 Nov 2026: one search box above every Outreach tab

Jonathan: the search bar belongs under To do / Waiting / Done / Everything,
"with auto filtering on the name of a space, or region, or any keyword". The
box now sits under the tabs on all four. It filters as you type: every word
typed must appear somewhere on the line (the space's name, city, country,
person, address, notes, stage, who it is assigned to, or why it is on the
list), in any order. On To do and Waiting, when nothing matches, a "Search
Everything" button looks further. Everything asks the database once typing
pauses (for the first word; the other words narrow the list on screen).

## 3 Nov 2026: Today, step by step (part 1 of 3; migration 239)

Jonathan: Nomad Maps needs to be "more intuitive, and to break things down into
very simple parts, that are step by step. Do this next, then this, and then
this." Mockup agreed (Nomad Maps: step-by-step Today), built in three parts.

Part 1, now: the admin opens on **Today** (the first item in the menu; the
control centre is the item under it, and ?admin=centre). Today shows every job
Next up knows, one at a time: "Do this next", what kind of job it is (someone
is waiting on us, outreach, waiting for your Go, pages), its title and why,
"How it goes" in 2 or 3 numbered steps (the same for every job of its kind),
one button that opens the screen where it is done, and Skip for today (kept on
this device until midnight). Beside it: "Then this", the jobs after it in
order (a tap brings one to the top), and "Waiting on others, nothing to do"
(spaces we wrote to with no answer yet, follow-ups planned for later). A bar
counts what was done today: a job opened from Today that has left the list, or
moved on to the next space, counts as done. Two jobs are new to Next up too:
unread owner Chats, and Outreach follow-ups whose date has come (migration
239, which also gives the waiting numbers).

Still to come. Part 2: the job happens inside the card (what we know, the
email, Send), and the Showing filter (Everyone's, Jonathan's, Leonie's).
Part 3: the five-item menu (Today, Inbox, Spaces, Pages, Owners and money,
More), one Inbox, and the tidy-up of old "they replied" boxes.

## 3 Nov 2026: Team edit, the team can change a space's details (migration 240)

Leonie opened a space's Owner account from the control centre, changed things,
saved, and they were gone: that screen is a preview and saves nothing.
Jonathan: "make it so we can edit coworking space details". Team edit is the
same editor (description, prices, opening hours, facts, website, Instagram,
WhatsApp, enquiry address; the promotion on Premium pages), for any space,
claimed or not, and it saves: admin_team_save files the change as a draft from
"team" and puts it on at once, the same way "Put on the page" does with an
owner's change, so the ten-minute website push writes it to nomadwise.io. No
email goes to anybody; the space's History shows it as the team's. Ways in:
"Edit details" on a space (the search, its card in Owners, its row), "Edit any
space's details" in Owners, and "Edit for real" on the preview's dark bar. The
preview stays a preview. Photos are still changed from the space in the
control centre (Photos). An empty description leaves the page's own text as
it is; writing one replaces the page's description.

## 3 Nov 2026: the search moves to the top middle

Jonathan: the search box in the menu was "not immediately obvious ... should be
top middle". On a computer, every screen beside the menu (Today, the control
centre and each tool) now has a bar across the top with a wide search box in
the middle: "Search any space, city, owner, email or claim", with Ctrl K (Cmd K
on a Mac) shown in it. It opens the same search as before. The small box in
the menu is gone. On a phone, Today has the same box at the top of the page,
and the other screens keep their search icon.

## 3 Nov 2026: the Owner account's menu runs down the left edge

Jonathan, on the Owner account (and Team edit): "Promotions and events" was
cut off ("Promotions and eve...") in the narrow menu card; "this left sidebar
should be all on the left side", like the Stay22 dashboard. On a computer the
menu is now a full-height white column down the left edge of the screen (252
wide), with the signed-in line, where enquiries go and the "What should we
build next" note under it; the space's name, the status and the tab sit to its
right. Labels wrap instead of being cut. On a phone nothing changes (the tabs
along the top).

## 3 Nov 2026: tidy old "they replied" boxes, one tap each

14 Outreach boxes said a space had replied, but the last message was weeks or
months old (many from 2025, brought in with the old history). Since the 2-day
reminder (migration 234) they would keep asking for an answer in Today. Now:
- Outreach's To do shows a gold note when boxes like that exist (replied over
  30 days ago), with "Tidy them, one tap each".
- The window lists each one (name, city, when they wrote, the start of what
  they wrote) with three buttons: Still talking (back to Waiting, follow up in
  a week), Done with them (put aside, noted), Not now (put aside, back in To
  do in 3 months). Nothing is sent. Each choice is noted on the box.
- In Today, while the one waiting longest is over a month old, the job is
  "Tidy old 'they replied' boxes" (it opens Outreach with the window open),
  in place of "Answer [space]".
Also on 3 Nov: Fora 22 Manchester Square, Time To Cowork (Lisbon) and The
Workspace by Amparo, all permanently closed on Google, were set to retire (as
the Retire button does).

## 3 Nov 2026: the "claim approved" emails open warmly (migration 241)

Jonathan, on the email a new space got when we approved its claim: it opened
"Done: we have confirmed you are with OUR HQ...". That reads like a note to
ourselves, not a message to someone who has just joined. Now the free one
opens "Good news: we've confirmed you're with OUR HQ, so its page on
Nomadwise is now yours to manage.", and the Premium one "Good news: OUR HQ is
now on Nomadwise Premium." The "not live yet" line is two shorter sentences:
"Your page is in our publishing queue. We check every new page before it goes
live, and we'll email you the link as soon as it is." Nothing else changes.

## 3 Nov 2026: paste a price list, get the prices filled in (migration 242)

Jonathan: several spaces (OUR HQ in Glasgow, for one) typed their whole
price list into their description, and their Prices part stayed empty. "Copy
and paste your price list into this field, press a button, and then it will
update, and then it says please review."
- The price editor has "Paste your price list". The owner pastes prices from
  their website, a brochure or anywhere, and presses "Turn into prices".
  Claude (the key already in Vault) reads it and the list fills in: one price
  per item, in the right group (coworking, meeting rooms, private offices,
  other), with the amount, "from" where the text says so, a short note (like
  "4 people") and the currency. A price with the same name as one already
  there is updated rather than added twice.
- A green note then says how many were added and asks the owner to check
  each one and press Save. Nothing is saved until they do, and every price
  still goes through Price check before it reaches the page.
- "Use the prices in my description" fills the box from the description.
  On the page view, when the description has prices and the Prices part is
  empty, "Turn them into prices" does it in one tap.
- 10 a day per space, 300 a day in all. Owners of the space and the founders
  only. Tried on OUR HQ's description: 8 prices, all correct (private
  offices from 225 a month, hot desk 89, dedicated desk 99, day pass 18, and
  the four meeting rooms by the hour with their sizes).
- The prices stay in the description too; the owner can take them out there
  if they like.

## 3 Nov 2026: a page's first prices go up by themselves

OUR HQ's first prices (approved in Price check) all failed with "This page
has no products on the website yet, so there is nothing to copy its settings
from. Add the first one in Webflow." Every newly claimed page without prices
would have hit the same wall. Now (scripts/webflow_products.py) a page's
first product takes its settings from the page itself: the page's country
and photos, no commission (none agreed), VAT as the price says. It is marked
as the page's "from" price, and the page's "Products On" switch is turned on
(and the page republished) so the price list shows. Further prices added in
the same run copy that first one as usual. A page that is not on the website
yet says so instead.
For OUR HQ itself the first price (Day pass) was made by hand in Webflow,
Products On switched on, and the other seven went through the push.

## 3 Nov 2026: price cards and one-price enquiries on listing pages (migration 243)

Jonathan liked OUR HQ's own price cards and asked for the best way to show a
space's prices and make enquiring easy. Researched 12 coworking sites and 10
marketplaces (notes in the Nomadwise project, listings/2026-11-03-price-cards-
and-enquiry.md), mocked it up (Design canvas "Price cards for listing pages"),
and after his notes (a proper date picker; the site's own look with 10px
corners, Roboto, red #FF444F, teal #05434F; one price at a time, not ticks)
built it:
- nomadmaps.io/prices.js (app/web/prices.js), loaded on nomadwise.io by a small
  Webflow site script, filled in by the build like chat.js
  (scripts/export_map.py). It asks page_prices(slug) (migration 243) for the
  page's live prices (venue_products) and, under the description, shows one
  card per group (Coworking, Private offices, Meeting rooms, Other) with the
  page's own photos, the group's "From" price, and every price as a choice.
- Pick one price; on a computer the enquiry sits beside the cards, on a phone
  a bar at the bottom opens it full screen. How many people, when (a calendar
  with Next Monday / 1st of next month / I'm flexible; Today / Tomorrow for a
  day pass or a room), for a meeting room the time and how long, name, email,
  optional note.
- Sending fills the page's existing enquiry pop-up form (Research Form) and
  sends it through Webflow, so it reaches Nomad Maps exactly as before (import
  every ten minutes; free pages 2 to the space, then held for Premium). The
  message reads "Asking about: Hot desk (£89 /mo) / People / Starting / ...".
- Switch: sync_settings 'price_cards' {"on": false, "slugs": [...]}: OUR HQ
  only to begin with; "on": true shows it on every listing page with prices.
- The old booking-engine parts of the template (the hidden product lists, five
  "Page Request Form" forms, the old prices pop-up) are left as they are,
  hidden; nothing here uses them.
- Checked in a headless browser on a computer and a phone (pick, calendar,
  send, the message sent), and by a second reviewer (periods for bundles like
  "10 Day Passes", VAT notes, scroll lock, a stale thank-you, Webflow's own
  submit, focus inside the phone sheet), all fixed.
Same day, after seeing it live on a laptop: the page's main column there is
about 640px, so the cards were squeezed beside the enquiry. The layout now
follows the column: 820px or wider, the enquiry beside the cards (as on a big
screen); narrower, the cards two across with the enquiry under them and a
small floating bar ("Hot desk · Enquire") that takes you down to it; on a
phone the bar opens the enquiry full screen.
Jonathan, seeing it live: "within the current layout and template, it looks a
bit big". Scaled down to the template: heading 21px, card titles 17px, prices
21px, rows 14px with less padding, photos 110px tall, fields 40px, Send 44px,
panel 320px, calendar days 34px. Phones keep bigger touch targets and 16px
fields (so an iPhone does not zoom in). The enquiry now sits beside the cards
from a 760px column.
Live check after that: the site's own styles make every form label bold with
space under it and give every line 20px, so the price notes looked bold and
the rows tall. The cards now set their own label weight, margin and line
height.
Jonathan, 3 Nov evening: "as much as I really like the styling of it, it
doesn't feel right. It feels a bit cramped", and the floating bar bottom right
on a laptop was not clear. The listing template is a fixed 980px: a 682px
middle column and a 210px right column, too narrow for the calendar. So:
- the cards are one per row across the middle column, the page's photo on
  the left and the prices on the right (photo on top on a phone);
- picking a price shows "Enquire about <price>" in that card, which opens the
  enquiry in a centred pop-up (460px; full screen on a phone), like the
  page's own Send an enquiry pop-up; Esc, the X or a click outside closes it;
- no floating bar and no enquiry beside or under the cards.
On a phone (Jonathan's screenshot of the earlier version): the bottom bar sat
under the chat button and the card did not fill the width. Both went with the
pop-up version (no bar; cards full width). The enquiry pop-up now also sits
above the chat button while open (the chat button is at the very top layer),
so the button never covers Send, and leaves room for the iPhone's home bar.
After compact mockups (Design canvas, "Compact options"), Jonathan chose: on a
computer the price list (option B), on a phone the tabs (option A), every
price with its own Enquire button that opens a pop-up with the form, "super
slick, as if we are a fully funded series A SaaS". Built:
- Computer: one box; per group a 88x66 photo, title, spec and From price; each
  price a row with its price and an outlined Enquire button (fills red on
  hover).
- Phone: tabs with each group's From price; the group's photo at 16:10; rows
  with the price in bold and Enquire.
- The pop-up: fades and lifts in over a blurred page (slides up full screen
  on a phone); the header shows the photo, "Enquire at <space>", the price's
  name and a price tag. One-tap choices for how many people (Just me, 2, 3-5,
  6-10, 10+) and, for rooms, how long; a calendar inside; name and email side
  by side; an optional note; Send fixed at the bottom with a spinner while
  sending. A mistyped email is flagged when you leave the box and cleared as
  you fix it. Sent: an animated tick, "Enquiry sent", a summary (what,
  people, when, time) and Done, which returns you to the Enquire button you
  used. Esc, X or a click outside close it; Tab stays inside; arrow keys move
  along tabs and choices; no motion for people who ask their device for less.

## Outreach: see the whole email when tidying old replies (3 Nov 2026)

Jonathan: "to be able to determine what action to take, I need to be able to see the full email … currently it's cutting it off."

The "Old replies to settle" window showed only the first 140 characters of each reply. Each line now has "Show the full email", which opens the whole message in place (scrolls if long, text can be selected and copied), and "Show less" to fold it again. When there is more than one message with that space, "All messages (n)" opens the full back-and-forth. Display only; nothing about the data changed.

## Enquiry pop-up: just a calendar, name and email on their own lines (3 Nov 2026)

Jonathan: the quick picks ("1st of next month", "I'm flexible") felt strange; "they will just be used to selecting a date". Removed all quick-pick buttons, the calendar alone remains (it still opens on next Monday for monthly options, tomorrow for day and hourly ones). Name and email were squeezed side by side, now each has its own full-width line. More space under the price list so it doesn't sit tight on the map.

## Everyone who enquires gets an email straight away (migration 244, 4 Nov 2026)

Jonathan: "i would kind of expect to receive a confirmation email sent to user who enquired, to confirm the information they submitted, and to let them know what is happening."

Before, the person was only emailed once the enquiry had gone to the space, nothing showed what they had sent, and the import ran every few hours (GitHub's schedule), so even that was late. Enquiries waiting for a founder, held for Premium, or sent to a Verified space's enquiry address got no email at all.

Now, as soon as an enquiry is filed: "Your enquiry has been sent to X" when it went, or "We have your enquiry for X" when it waits for us (the "sent" one follows when it goes). Both repeat what they sent and their details. The page asks for the import to run the moment the form is sent (enquiry_nudge, at most once a minute), so this arrives within minutes, for the price list and the site's own Send an enquiry pop-up alike.

Team tests (any @nomadwise.io address) never go to the space or use one of its free enquiries; the tester gets the email the person would have had, marked [Test]. Added after Jonathan's test enquiry to OUR HQ nearly went to them as free enquiry 1 of 2.

## Outreach: Invite to claim in the old replies window (4 Nov 2026)

Jonathan: "most of the time its going to be that its worth (if we have their email) to reach out to them letting them know that they can now claim their free listing on nomadwise … so an option for this would be great straight away."

Each old reply with an email address now has "Invite to claim" first. It opens the usual email window with the claim email ("We have been in touch before…" for a space on the site, "Listing X on Nomadwise" for one that is not), to read and send; once sent, the line is settled. A space that has already claimed gets its Owner account email instead.

## Outreach: message history as a timeline (4 Nov 2026)

Jonathan: "the timeframe Jul24 for example isn't big enough, its too difficult to get a sense on timeline and which is the oldest to newest".

The history window now opens with a summary ("4 messages over 1 year and 2 months, Jul 2024 to Sep 2025. Last one 1 year and 2 months ago"), shows the newest first with a button to turn it round, and each message has a coloured "We wrote"/"They wrote" tag, the full date in bold ("Thu 11 July 2024"), the time and how long ago, NEWEST/FIRST marks, and the time between messages on the line that joins them.

## Email signature: nomadwise.io (migration 245, 4 Nov 2026)

Jonathan: "the nomadwise in the signature should be nomadwise.io (all nomadwise red)". Every designed email now signs off "Co-founder, nomadwise.io", the whole address in Nomadwise red and linked to the site.

## Corners are 8px, as on the live site (4 Nov 2026)

Jonathan: "the border radius should always be, I think it's 8 pixels ... consistent with the styling that we currently have within NomadWise on the live site." Checked on the live OUR HQ page: the gallery photos, the Send an enquiry button and the opening hours box are all 8px (only the old dropdowns and the outer page container are 10px). The price list and enquiry pop-up (app/web/prices.js) move from 10px to 8px. Fully round buttons (close, arrows) stay round.

## Hub53 (Chiang Mai): prices checked and the price list switched on (4 Nov 2026)

Jonathan: show the new price list on a space with many prices too, "cross check that with what the actual live prices are now on the Hub 53 website", done the same way as OUR HQ.

Checked hub53.com/coworking on 4 Nov 2026 against the 30 prices we had (from Aug 2025), through the usual Price check route (import_price_check, batch hub53-2026-11-04, then Go on each, written to Webflow by the website push):
- 19 updated: passes up 6 to 100 baht (day pass 189 to 195, month 24 hours 3,299 to 3,399...); names tidied in the OUR HQ style with the period in brackets ("Medium office (month)"); the 15 sq m room is now a "large room" private office on their site, so it moved from Meeting rooms to Private offices.
- 11 removed: the call rooms (now free for members) and the 4-hour, 8-hour and 6-month prices, which their website no longer offers.
Hub53 added to sync_settings price_cards slugs; still only OUR HQ and Hub53 show the price list.

Price list fix seen on Hub53: the group line said "3 to 3 people" when every size was the same; it now only gives a range when the sizes differ.

## Enquiry pop-up: people buttons the same width, plain hyphens (4 Nov 2026)

Jonathan: "I don't like that the 2 is less wide than 3 to 5. So it should be uniform." and the en dash in "3–5" "reads as if it's AI ... change it to a dash ... as I would write it as a human". The five "How many people?" buttons now share the row equally, and read 3-5 and 6-10 with an ordinary hyphen. House rule from now on: no en or em dashes in anything a visitor reads.

## Emails in Nomadwise red, with the logo (migration 247, 4 Nov 2026)

Jonathan: transactional emails must "never have ... orange ... It has to be the nomadwise red color. And it should be the nomadwise logo and nomadwise branding", corners 8px. The designed email (email_html, used by owner, claim, enquiry and confirmation emails) used #E0442E, an orange red, for buttons, links, the signature and the "nomadwise" word at the top. All of it is now #FF444F, and the top shows the real logo (the website header logo, saved as app/web/email/nomadwise-logo.png, served at https://nomadmaps.io/email/nomadwise-logo.png, 600x178 shown at 150x44, alt text "nomadwise.io"). Corners were already 8px (migration 246).

Also agreed (not built yet): user-facing pages use Nomadwise red; business-facing areas (the partner area) may use a light blue accent instead, never the dark turquoise.

## "Held for Premium" email shows what was asked (migration 248, 4 Nov 2026)

From Jonathan's open list ("do these"). When a free page has used its 2 free enquiries, the owner's "A new enquiry for X is waiting for you" email now shows what was asked (the Asking about, People, Day or Starting, and Time lines from the enquiry), never who sent it or their message: "Their name, email and message come with Nomadwise Premium." An enquiry from the site's older pop-up, without those lines, says the message, name and email come with Premium.

## 2026-11-04: "Enquire" becomes "Request" on the price list

Many visitors are not native English speakers, and "Enquire" is a formal
British word. Jonathan chose "Request" (short, and close to the word in many
languages). In app/web/prices.js: the price button says "Request", the pop-up
header "Send a request to <space>", the button "Send request", the done view
"Request sent", and the intro "Sending a request is free and there's no
obligation." Analytics event names (price_enquiry_opened/sent) are unchanged
so the numbers stay comparable. Emails and the site's own "Send an enquiry"
button are not changed by this.

## 2026-11-04: "enquiry" becomes "request" in the visitor's emails and the Send button

Follows the price list change. Migration 249 (applied live) changes the three
emails the visitor gets: "Your request has been sent to ...", "We have your
request for ...", "Your request for ..." (space unreachable), and "Thank you
for your request on Nomadwise." Emails to spaces and admin text are unchanged.
In Webflow (Coworking Template) the "Send an enquiry" buttons and the pop-up
heading now say "Send a request", and the sent message says "Thanks, your
request is on its way to the space, who will reply to you directly."

## 2026-11-04: "Temporarily closed" from the Owner account (CR-36)

An owner marks their space temporarily closed by picking the day it opens
again (Owner account, under Opening hours: "Closing for a while? Mark as
temporarily closed"; then "Change the day" or "We are open again"). It is
live at once, without review: a wrong "closed" only affects them. Team edit
can set it too. Migration 250: venues.owner_reopens_on (+ set_at, set_by),
owner_set_closed(venue, day) (owner or admin; day must be after today and
within a year; null clears), owner_page_extras returns reopens_on while it
is in the future, and page_prices now also returns "closed" for every page
(the price list gate is unchanged). prices.js shows a notice under the page
title, "Temporarily closed. <Space> opens again on <Monday 1 December 2026>.",
on every listing page until that day, then nothing. Google's own
business_status is still not shown on the page. The page preview inside the
Owner account says "Send a request" like the live page.

## 2026-11-05: Website badges in the Owner account (CR-26)

The "Website badges" tab (a "Coming very soon" placeholder since 24 Oct) now
hands out the badges, in Leonie's design from 2 Nov: a white badge with a thin
grey outline and the round Nomadwise logo, which works on light and dark
websites. Free pages: "Find us on nomadwise.io". Premium pages: "Verified by
nomadwise.io", the logo with a red tick. Each in two shapes, One line
(268/270x48) and Square (128x128). "Copy code" copies a plain link to the
space's page with the badge image (title "<Space> on Nomadwise", no keyword
text); it gets smaller by itself in a narrow space (max-width:100%), never
bigger. "View code" shows the code. Like The Sauna Guide's page: a "Why add a
badge?" box (trust; copy and paste; phones and computers; gets smaller; links
to the page) and a one-line note per badge. Below them, "Download media pack (ZIP)", like The Sauna Guide's: both
badges as large PNGs (nomadwise-media-pack-free.zip / -premium.zip), with
"Free to use. If you post it, tag @nomadwise.io on Instagram and we will
share it." The tab shows the
badges only once the page is live (website_status released). Images:
app/web/badges/*.png (2x for websites, -large 4x for social), rendered from
HTML with Roboto; the logo is cut from app/web/email/nomadwise-logo.png. Not
built yet: the window sticker with a QR code, the notice in My listing, the
lines in the owner emails, and the outline/red versions for
unusual website colours (Leonie: optional).

## 2026-11-05: Website badges in three styles (CR-26, Jonathan)

Jonathan wanted Leonie's alternatives too, so owners have a mix. Each badge
(One line, Square; Find us on / Verified by) now comes in White (logo in
colour, works on any website), Red (red badge, white line logo and words,
stands out on light websites) and Outline (see-through with a white border,
white line logo and words, for dark websites and photos). A White / Red /
Outline switch on each badge card changes the preview (Outline on a dark
background) and the code. Files: <kind>-<shape>[-red|-outline].png and
-large.png in app/web/badges; the white ones keep their names, so code
already copied still works. The white line logo is traced from the colour
logo (palms, sun, cloud and wave outlines, ring). The Verified tick on Red
and Outline is a white disc with the check cut out. The media packs now hold
all six images for the plan.

## 2026-11-05: Website badges are real SVGs, logo redrawn (CR-26)

Jonathan: the traced white logo looked rough; the badges must be SVG and
premium. With the site's logo SVG (he pasted it), every badge is now a real
SVG in app/web/badges (<kind>-<shape>[-red|-outline].svg), with the words
drawn as shapes in Roboto, so they are sharp at any size and look the same on
every website. The code owners copy now points at the .svg; the .png files are
made from the same SVGs (preview in the Owner account, media pack; old copied
code still works). The white line logo is redrawn from the vector shapes:
ring, palms and sun filled, clouds and waves as lines; on Red and Outline the
Verified tick is a white disc with the check cut out and a small gap around
it. The media packs now also hold the SVGs (svg/ folder). Sources and how to
remake them: scripts/badges/README.md; icons in brand/.

## 2026-11-05: Owner Settings with email switches, and our own page counts (migration 251)

Step 1 and 2 of the owner performance work (project doc
listings/2026-11-05-owner-performance-and-settings.md).

- Owner account: new "Settings" item in the left menu (above Inbox &
  support). Account: the sign-in email and where requests go (the existing
  Change window). "Emails from Nomadwise": New requests from people and
  Updates about your page are always on; Replies from Nomadwise and Monthly
  performance have switches that save straight away. One column, max 760px,
  so it works the same on a phone. In a founders' preview the switches show
  but nothing saves.
- owner_email_prefs (one row per owner email, made on first change):
  monthly, chat_replies, token (for the "Stop monthly updates" link in the
  monthly email, owner_email_pref_off(token, key), no sign-in).
  owner_wants_email(email, key) is true unless switched off.
  chat_email_sync now skips the email when chat_replies is off (the messages
  stay in the chat and are not sent later).
- page_counts (venue, kind view|directions, day, n) and page_hit(slug, kind),
  callable by anyone, adds 1 (capped at 5,000 a page a day). prices.js calls
  it once per visitor session per listing page for the view, and for a tap on
  any Google/Apple Maps link on the page (the pin under the title, the map
  button, the mobile map link). No cookies: sessionStorage only. Reason:
  PostHog only sees visitors who accept cookies (median 2 views a page a
  month), too low to show owners.

## 2026-11-05: Website badges are Leonie's final files (CR-26)

Leonie sent her final media pack (all distances centred, a reduced logo on the
outline version for better visibility). Her SVGs and PNGs replace the
generated ones in app/web/badges under the same names, so code owners already
copied keeps working (it now shows her badge). Sizes: pill 210x44 (Find us on)
/ 212x44 (Verified by), square 104x104. Corners changed from her 10px to 8px
(house rule). Her "plus" is Premium: the media packs use "premium" in the
names and README. Red kept as one of three styles: Leonie and Jonathan had
said white alone is enough, but on 5 Nov Jonathan asked for the alternatives
so owners have a mix; Leonie: "if you believe it's needed we can leave it".
The badge cards in the Owner account now fit a phone screen (width up to 320).

## 2026-11-05: Listing pages show the new Verified badge (Leonie)

Leonie: make the "Verified by Nomadwise" mark on our own listing pages match
the website badge. In Webflow the global class verified-badge (the green
"Verified" chip next to the country on Premium listing pages) now shows
https://nomadmaps.io/badges/verified-line.svg as a background, 154x32,
line-height 32px (the site's custom code forces height:auto !important, so
the height comes from the line height); the word "Verified" stays in the
markup for screen readers, transparent. Only the listing template uses the
class. The page preview in the Owner account shows the same badge image.

Update the same day: Leonie made a chip for this place instead,
verified-chip-green-nomadwise-io.svg (in the media kit Drive folder): 190x30,
light green #E3F2E7, corners 6px, logo with the red tick, "Verified by" in grey
and nomadwise.io in red. It is app/web/badges/verified-chip.svg (her drawing;
the "Verified by" lettering is the same outline as in her line badge, scaled
by 24/23, which matches her file exactly) with PNGs at 2x and 4x. The
verified-badge class now uses it at 190x30, line-height 30px, corners 6px. The
Owner account preview shows verified-chip.png at 171x27.

## 2026-11-05: Performance in the Owner account (step 3)

Jonathan, 5 Nov: Performance in the left menu (above Settings); never show a
number that is 0 ("its about showing activity worth showing"); keep the By
month chart; always end with "Get more from your page".

- Migration 252: page_google_days (Search Console impressions and clicks per
  listing page per day), page_google_queries (top 10 searches per page, last
  90 days), gsc_listing_imports (one row per import), gsc_listing_import (for
  the service role only), page_parts (the checklist: photos, opening hours,
  description, prices, Wi-Fi speed; next step prices first, then photos,
  description, Wi-Fi, hours) and owner_performance(venue, 30|91|365 days).
- Google numbers come from the "listing_google" Apps Script in the Nomadwise
  GSC feed sheet (scripts/gsc/listing_google.gs): every morning the last 10
  final days and the searches; once, the last 16 months. It calls Supabase
  with its own secret key, which Jonathan creates in Supabase and keeps in
  the script's properties (SUPABASE_SECRET_KEY); Claude never sees it.
- Page views and Directions taps: page_counts (migration 251), since 5 Nov.
  "Up X%" only when it went up and only when the period before is fully
  counted; no down arrows.
- Requests: everything but closed ones; held ones say "waiting for Premium",
  and a free page that has used free requests gets "You have used X of your
  2 free requests ... See what Premium adds" (the 2 free requests are for the
  life of the page, not per month).
- The tab: period switch (Last 30 days, 3 months, 12 months, three equal
  buttons), number cards (two a row on a phone), By month (Google red, page
  views dark, same scale, last 6 months with this month so far; shown once
  two months have numbers), What people searched for (last 3 months),
  Latest requests, Get more from your page (progress, NEXT STEP with its
  button, the checklist with Add; Wi-Fi is "Tell us", as Nomadwise checks
  it). The Add buttons open My listing with that part ready to edit.

## 2026-11-05: The monthly performance email (step 4), from Postmark

Jonathan chose Postmark for it (in line with Leonie's owner email plan).

- Postmark template "owner-monthly" (Standard, layout "nomadwise-layout"),
  source in scripts/postmark/owner-monthly.html and .txt. It is the merged
  A + B + C design: big "Shown in Google search" with "up X% on <month>" only
  when it went up; tiles for page views, asked for directions and requests,
  each only above 0; "You have used X of your 2 free requests" on free pages
  that used some (life of the page, not per month); six months of Google
  bars once three months have numbers; "Get more from your page" with
  progress, NEXT STEP and the checklist; Open your Owner account; footer with
  Choose which emails you get and Stop monthly updates.
- Its own transactional stream "monthly" (Monthly performance (owners)), so
  its reputation stays apart from lifecycle and enquiries.
- Migration 253: owner_monthly_model (the template model), owner_monthly_send
  (month, test address, one space, dry run), owner_monthly_run and the cron
  job owner-monthly (09:23 UTC on the 4th to the 10th: sends last month once
  Search Console has the whole month, or on the 8th regardless). One email
  per space per month (owner_emails kind monthly, ref
  monthly:<space>:<YYYY-MM>); payload left out so owner_emails_retry does not
  re-post it to /email. A space with nothing at all that month gets no email
  (Jonathan: only activity worth showing). A space whose owner joined (claim
  approved) in the last 10 days of the month, or later, gets no email for that
  month; its first one comes the month after (Jonathan, 5 Nov: "it will kind
  of be pointless"). Test sends ignore this rule.
- "Stop monthly updates" opens nomadmaps.io/stop/?t=<token>: a page with one
  button (so mail programs that check links do not switch it off), which calls
  owner_email_pref_off. stop.js gets the public key filled in at build time
  like prices.js (scripts/export_map.py).
- Editing the template later: pg_net has no PUT, so it is delete and create
  again through the API (the template goes live on save; test with
  owner_monthly_send(p_test_to => ...) first).
- Performance tab: number cards are now four to a row on a computer and two on
  a phone, so a lone number does not stretch across the page.

## 2026-11-05: Monthly email minimum, test copies, name and location in Settings, prices as on the page

- Monthly email (migration 255): "Shown in Google search" only from 20 a month
  (Jonathan: "20 as min"); below that it leads with page views, directions and
  requests and the checklist, and a space with under 20 and nothing else gets
  no email. The six-month bars follow the Google number. The Performance tab
  still shows any Google number above 0. A test copy (owner_monthly_send with
  p_test_to) now carries a Stop link that switches nothing off. First test
  copy (Kopi Club, October) sent to hello@nomadwise.io on 5 Nov at
  Jonathan's request.
- "Request a change" (Jonathan, 5 Nov): one thing per window, no Wi-Fi /
  Location / Name choice. On My listing and in Performance it is "Update
  Wi-Fi speed" only. The name and the location are asked for in Settings,
  in a new "Your space" panel (each with Request a change); the note on My
  listing now says to go to Settings for those.
- My listing's Prices part (Jonathan: "this prices section should reflect how
  it looks on live") now draws the price list as the live page does
  (prices.js): groups with a photo, "FROM" price and spec ("3 options · by
  the day"), every price with its note and a Request button; tabs on a phone
  (under 560px wide). The grouping rules are prices.js's shape(), ported to
  Dart (_lpShape); keep the two in step.

## 2026-11-05: The monthly email, simpler (option B with a small grey tip)

The first test copy came out broken: in Postmark's template language a
detail inside a show/hide block must be written {{../name}}, blocks cannot
sit inside other blocks, and lists need {{#each}}. The empty "Next step"
button linked to nothing (Spark warned about an "app:" link).

Jonathan then asked to simplify it ("I think we need to simplify it") and
chose option B, with the small grey tip from the earlier mock-up instead of
the big NEXT STEP box. The template "owner-monthly" now has: heading, the
Google number (from 20) with "up X%" only when last month had 20 or more
("more than double <month>" from 100%), small boxes for page views,
directions and requests above 0, a grey "One thing to try in <next month>"
tip with one link, Open your Owner account, sign-off and footer. No chart,
no checklist, no free requests line. Migration 256 has the model; the
template source is scripts/postmark/owner-monthly.html and .txt. Checked
with Postmark's own renderer (templates/validate) before a second test copy
went to hello@nomadwise.io.

Later the same evening, after more rounds of options (Kit- and Ahrefs-style
round-ups, cleaner notes), Jonathan went back to the first mock-up's Email B
("along this maybe") and then picked "four big numbers" for the numbers
("go for 2"), because a label on the left and the number on the right is
hard to read. The live template "owner-monthly" (replaced in Postmark,
template id 48615465) is now: "OCTOBER 2026 · <SPACE>", "Your page was
busier this month" (only when Google went up; otherwise "Here is how your
page did in <month>"), the numbers above 0 two by two (big number, a small
icon and what it is, a grey note: "Up from 150 in September", "2 of 2 free
used"), thin lines between them, the six-month Google bars only when this
month went up (no falling charts), a grey "One thing to try in <next
month>" tip with a lightbulb, a red Open your Owner account button, and
"Jonathan and Leonie, nomadwise.io". The icons are PNGs in
app/web/email/icons (email programs do not show SVG); the numbers grid is
built in owner_monthly_model as HTML (grid_html) because Postmark's
template language cannot nest blocks. The header stays the shared
"nomadwise FOR SPACES" layout from the owner email setup.

## 6 Nov 2026: "enquiries" is "requests" for owners and nomads

Jonathan: change the Owner account wording to requests, to match the website's "Send a request". Changed every word owners or nomads see in the Owner account, the claim form, the plan picker, Plan & billing (including the cancel reason "Not enough requests yet") and the request form. Code names, database columns, analytics events and the team's own control centre keep "enquiry".

## 6 Nov 2026: monthly email footer links sit in the grey area

Jonathan: "Choose which emails you get" and "Stop monthly updates" go in the grey area below the white card. The monthly email now uses its own layout, "nomadwise-layout-monthly" (scripts/postmark/owner-monthly-layout.sql): the shared layout plus those lines at the top of the grey footer. The shared layout is untouched. The owner-monthly template (now id 48615927) lost its own footer paragraph.

## 6 Nov 2026: owners test their Wi-Fi at the space (migration 262)

Jonathan: a box to type the speed invites "oh, it is like 600", and a speedtest.net screenshot adds friction. Now "Test your Wi-Fi" in the Owner account (My listing, the Performance checklist and the monthly email's tip) runs a speed test in the browser: four downloads at once for about 12 seconds from nomadmaps.io, so nothing is typed. Before it runs, the device's location is asked for; the database works out the distance to the space's pin. Only a test within 250 m of the pin, with the location known to within 300 m and not on mobile data (Android phones say so; iPhones cannot), can go on the page, when the owner presses "Put it on my page". That sets venues.wifi_speed_mbps and wifi_owner_tested_at, posts a line in Inbox & support, and asks the website sync to write Average Internet Speed on the page; the nightly pull then leaves that speed alone. Every test is kept in owner_wifi_tests with the verdict, distance, network fingerprint (the same one nomads' tests use) and the connection's country when the request carries it. Owners who cannot test at the space send a Speedtest result link instead, which arrives in Inbox & support for the team to check, as the old text box did.

## 6 Nov 2026: cafes have no price list (migration 265)

Jonathan: the price list is for coworking spaces and should not appear for cafes; the cappuccino price was always more a fun gauge of how pricey a place is. A cafe's My listing now shows a small "Cappuccino price" part (currency and one amount, approved like any change) instead of Prices, and "Prices" leaves a cafe's checklist in Performance and the monthly email.

## 6 Nov 2026: photos count as done at five (migration 266)

Jonathan: a space with one photo should be told to add more. The page's gallery has room for five, so the Photos step in Get more from your page is done at five. With one to four, the checklist reads "1 of 5 added" and the next step (Owner account and monthly email) says "Add 4 more photos".

## 6 Nov 2026: page views from before our counter (migration 267)

Jonathan: owners should see page views from before 5 November. Ahrefs Web Analytics (cookieless, free in API units, project 7319229) has daily page views per listing page since mid-2025. Loaded 1 Jul 2025 to 4 Nov 2026 for the 17 spaces with an owner (1,047 views on 596 days) into page_counts as 'view'. The note under Performance now dates our own counter from the first Directions day. For a new owner, pull their page with web-analytics-top-pages-chart (daily, csv) and load it with import_page_view_history in a migration.

## 6 Nov 2026: page view history for every listing page (migration 269)

Jonathan: owners should not have to ask for their history. Migration 269 loads Ahrefs' daily page views for every other listing page too (990 pages with views, 58,189 page views, 1 Jul 2025 to 4 Nov 2026), so a space that claims later sees its whole year at once. Nothing more to load: from 5 Nov our own counter covers every page.

## 6 Nov 2026: the Performance chart follows the period buttons (migration 270)

Jonathan: the By month chart should change with Last 30 days, 3 months and 12 months. Now: Last 30 days shows 30 days (By day), 3 months shows 13 weeks from Monday (By week), 12 months shows 12 months (By month). Bars and labels size themselves to the space, so 30 days fits on a phone.

## 6 Nov 2026: Add a location in the Owner account

Jonathan: Sierra Cartel and AMANO both asked how to list a second place. Settings now has "Your locations" (every space on the account, with Open to switch) and an Add a location button. It opens the claim form inside the app as "Add a location": the sign-in email filled in, no old claim draft put back, a heading that says new locations are checked first. The claim goes through the normal review; once approved it is in the same Owner account. Free; group pricing is still to be agreed with Leonie (listings/2026-10-22-multi-location-owners.md).

## 6 Nov 2026: where locations live (options E, F and G; replaces the Settings panel above)

Jonathan chose from the design canvas "Owner account: branches options" (E + F + G), open to Leonie's changes. Settings no longer lists locations. Instead:
- E: the space's name at the top is a menu for every owner: their location(s) with a tick on the one shown, See all locations (groups), and Add another location.
- F: a quiet "Run another space? Add a location" link at the foot of the side menu on a computer.
- G: owners with 2+ locations get "All locations" first in the side menu and land on it: one row per location with its plan and last 30 days (page views, shown in Google, requests; owner_locations(), migration 281). A row opens that location.
Word: Locations, not branches.

## 7 Nov 2026: Owner activity, and "Looking for something?" (migration 283)

Jonathan: learn exactly what each space does when they log in, what works and what doesn't, and ask them what they are looking for, so the Owner account keeps getting better for them.
- Every visit to the Owner account is recorded step by step (owner_sessions, owner_activity): device and screen width, where they came from, each tab opened and how long they stayed, each part of My listing started, saved or left without saving, and buttons such as See my page, the Performance period, the name menu, Wi-Fi test, badges, Add a location. Founders' previews are not recorded; our own visits are marked team and hidden by default.
- "Looking for something?" (owner_wishes): a small window where owners type what they wanted to do, in their own words. Always there as "Can't find something? Tell us what you need" (under the side menu on a computer, at the foot of the page on a phone). It also asks by itself, but only when someone seems stuck: 4+ tabs in two minutes without changing anything, or two parts left without saving. At most once a visit and once every 14 days. ?ask in the link shows it, to try.
- Closing the loop: in the control centre's new Owner activity view each request gets New, Planned, Done or Not now and a reply. Done with a reply shows in their account once: "You asked for this. It's here now."
- Owner activity view: headline numbers, what they asked for (with what they did just before), which tabs are opened or ignored, which parts are started vs saved, what else they press, and every owner with each visit in plain words.
Session recordings are not possible: the app draws on a canvas, so recorders see a blank page.
- 8 Nov (Jonathan: "do what you think is best"): Planned now also shows in the owner's account, once: "We're working on what you asked for", with our note or a default thank-you. Done still shows "You asked for this. It's here now", and can't be saved without a reply saying where to find it. Not now stays with us; the owner already got "we read every message" when they sent it, and a "no" note would feel cold.
- 8 Nov: a green number beside Owner activity in the control centre menu (and in the phone menu) when owners have asked for something nobody has answered yet (status New, our own tests left out). Answering a request (Planned, Done or Not now) takes it off the count.

## 8 Nov 2026: Claim plan (migration 284)

Jonathan: "I just want to know what action to take with each space, and to make sure it's recorded, so we can monitor", with "an easy and simple overview of how many there are, how many are done, maybe split between cafe and coworking and country".
- Control centre menu, under Outreach: Claim plan. Every page live on the site that nobody has claimed (964 on 8 Nov), with its one next step worked out from what we know: they replied, opened their claim page, follow up, send the email, check the address first, send a WhatsApp, message on Instagram, find an email address, covered by another space of the same company, written to and waiting, no way in yet, not now or declined.
- Top: how far we are (spaces, claimed, written to, with something to do, no way in), and the same split by type (coworking, cafes) and by country, each with a green line for claimed or written to. Tap a country to see only its spaces; chips for All, Coworking, Cafes.
- Each space has Open, which opens it in Outreach. Recording stays where it was: I sent it, Add an address, Log what they wrote. The space then moves to its next step by itself.
- Pages Google lists as closed for good (47) are left out and counted apart, for Quality. Live pages with no Outreach card get one where Outreach would take them.
- 8 Nov (Jonathan: "Some might be a case of messaging on WhatsApp or Facebook", "Or if they have a contact us form on their website"): Claim plan now also has the steps Use their contact form and Message on Facebook. Order when there is no email: WhatsApp, contact form, Instagram, Facebook, find an address. Each space has its main button (WhatsApp opens WhatsApp with the message written; Contact form, Instagram and Facebook copy the message and open the page) and a menu with every other way in it has. "I sent it" records it on the Outreach card as before; a contact form is recorded like WhatsApp, Instagram and Facebook. The website reader now also keeps the WhatsApp number, Facebook page, Instagram account and contact form it finds on a space's own site, and reads again the ~400 sites where it found no email (10 every 10 minutes, so about 7 hours). New short message invite_listed_wa for spaces listed a while; Outreach uses it too for WhatsApp, Instagram and Facebook.
- 8 Nov (Jonathan: when a reply comes in later, e.g. on Facebook, "how would I easily pull up that space"): a search box at the top of Claim plan finds a space by name, place, email, phone, Instagram or Facebook, and shows its step and buttons. Replies on WhatsApp, Instagram, Facebook or a contact form are not seen by the app: open the space in Outreach and press "Log what they wrote", which moves it to They replied.

## 8 Nov 2026: Spaces, one overview per space (migration 285)

Jonathan: "a crm style where I can easily pull up the overview on a space as quickly and easy as possible, and have a full overview, and status on where they are at in terms of if claimed, not reached out to yet, claimed but dormant, and all the info available".
- Control centre menu: Spaces (above Outreach). Every page live on the site, most visited first, with a search box (name, place, email, owner, phone, Instagram, Facebook) that is ready to type in as soon as it opens, filters by type, and a chip per status with its count.
- Status, one per space: Claimed · active (in their Owner account in the last 30 days), Claimed · dormant (not for 30+ days), Claimed · never logged in, Premium by us · not claimed, Replied, Opened claim page, Written to · waiting, Not reached yet, No way in yet, Not now or declined, Closed on Google.
- Tap a space for its overview: where they are in one sentence (e.g. "Claimed by Ana (ana@...). Last in their Owner account 34 days ago: dormant."), on the site since, claimed on, plan (paying or set up by us, renewal), page complete, changes waiting; numbers (page views 30 and 90 days, times shown in Google, requests, Google rating); every way in, each tappable (owner, request address, emails, WhatsApp, contact form, Instagram, Facebook, website); their Owner account use (days in, last in, visits and saves in 30 days, latest steps); what they asked for; Outreach (stage, last written to, last reply, follow-up, notes) with every message; claims. Buttons: their page, Outreach, their Owner account as they see it, their visits, full history.
- Also opens from: Outreach (a card's menu: Space overview) and Claim plan (tap a space's name).
- 8 Nov: "Replied" renamed "They wrote back: answer them" (Jonathan: "I don't get that line item") in Spaces, Claim plan and Outreach's steps. The buttons that log a reply keep "They replied".

## 8 Nov 2026: "Not now or declined" split into what really happened (migration 286)

Jonathan, on Ohana showing "Not now, declined or asked us not to write": "I can't find any proof that they ever said not to write or declined ... I want to know which one said no ... and which ones just didn't respond". Ohana was put aside by one of us in Outreach ("Not now") on 10 Oct 2026, never written to. In Spaces, Claim plan and Outreach now:
- Put aside by us (Outreach "Not now", now called "Put aside" there too): our choice, not their answer. The overview says when, whether anyone ever wrote to them, the ways in now, and that Bring back in Outreach puts them back.
- Said no (declined), Unsubscribed (asked us not to write, never again), Email bounced, Not for outreach: each its own status.
- No answer to our message stays "Written to · waiting".
On 8 Nov: 1 live unclaimed space put aside (Ohana); none said no or unsubscribed.
- 8 Nov (Jonathan: "what does that mean right now ... Do I need to do anything?"): each space's overview has a NOW line at the top of Outreach, gold when there is something to do and grey when not: no one has written yet (next step in the Claim plan); they wrote back (answer them); someone opened the claim page after our message (send the short note asking if they have questions); a follow-up date set (nothing until then, or send it once it has come); written under a week ago with no answer (nothing to do yet); written a week or more ago with no answer and no follow-up planned (nothing is sent by itself: one short nudge, or leave it). Days since and the channel are named, e.g. "We wrote 9 days ago on WhatsApp".

## 8 Nov 2026: control centre, fewer places and a clearer phone (design canvas "Control centre: tidier menu and phone")

Jonathan: "would it make sense for some things to live inside others? I'm trying to reduce the potential for it to become like overwhelming", and the phone's padding, space and what is needed. Built from the mock-ups he approved:
- Menu down the left: Today, Control centre, Spaces, Outreach, Chats, Quality, Owners, then More (folded; open when one of its tools is showing): Analytics, Users, Pricing, Review submissions. Control centre stays for now, until we go through what on it should move into Today.
- Outreach is one place with tabs Plan (the Claim plan), Cards (the Outreach cards) and Sequences. Owners: Activity, Flow, What they tell us. Chats: Owners (the chats) and Feedback inbox. Old links (?admin=claimplan, sequences, ownerflow, owneractivity, feedback) open the right tab. Counts: Owners shows unanswered owner requests.
- Phone: a bar along the bottom (Today, Spaces, Outreach, Chats, More, with counts), in place of the pop-up menu; hidden while the keyboard is up. More slides up: Control centre, Quality, Owners, then the less used.
- Spaces on a phone: no keyboard on opening; status and type as two short lists on one line; one tight row per space (name, then a coloured dot with the status, place and Premium).
- A space's overview: NOW right under the name (moved from the Outreach section), then three buttons the same width: Write to them (Outreach) or Owner account when claimed, Their page, More (Outreach or Their Owner account, Their visits, Full history). Numbers in a compact strip, three across on a phone.
- 8 Nov (Jonathan, on a phone: a newly queued space showed "0 of 3 photos needed before Approve" and Add photos, though the sync suggests up to 5): the suggestions arrive a minute or two after queuing (Studenterhuset: queued 15:21, 5 photos suggested 15:23), but the card did not refresh by itself. Now, while a queued space has no photos and no proposal yet, its card says "Finding up to 5 photos for you. They appear here by themselves in a minute or two." (with Add my own), the Approve button says "Finding photos…", and the list reloads every 20 seconds for up to 8 minutes until they are in.
- 8 Nov (Jonathan, Claim plan on a phone: "Is there wasted space here?"): the headline numbers were fixed-width boxes, one per row on a phone with half the width empty. Now StatGrid: three across on a phone, as many as fit on a computer, all the same width (Claim plan and Owner activity). The tabs above Outreach, Owners and Chats are slimmer, and the tool's own title bar under them is lower (48 px).
- 8 Nov (Jonathan, on "Covered by another space": "I don't know what action to take with this"): there is nothing to press on those. The group is now collapsed with the other "nothing to do" groups and titled "Covered by another space: nothing to do here"; each says "Reached when you send the email to <space>". The action moved to that space: its row says "Also mention: <the other space> (its page)", so the one email names both pages, and once it is sent the other counts as written to by itself.
- 8 Nov (Jonathan: "Reduce tidy up height, have as expandable. I'm finding that I'm not using this"): Next up on the control centre is one line (NEXT UP, the job, +9 more, a down arrow) until tapped; open, it has an up arrow to fold it again. Beside the list on a wide screen it stays open as before. Today keeps the same jobs as a list.
- 8 Nov (Jonathan: "Health check is clipping off the bottom on mobile"): the Health check sheet (and the phone's More sheet) may now be taller than half the screen and scrolls, so the Google spend line and "Check again" are always reachable.
- 8 Nov (Jonathan, Quality > Prices on a phone: "Filters at bottom here need better ux"): the five filters are one row that swipes sideways, shorter words with their counts where known (All 144, Your Go 6, Requested 0, Never checked, Checked), 8 px corners. The numbers fill the width (three across on a phone). On a phone the long explanation is under How it works, beside Copy requests on one line.

## 9 Nov 2026: Home in place of Today

Jonathan: "i dont think we should have today. this today is really meant for an attempt to work through action items. I think I should have it where I have an overview of what things I could do, and then I could choose what to do", plus charts of what we are working towards. Built from the mock-ups he commented on and approved ("looks good, lets go with that for now. build it"):
- Home is the first screen (nomadmaps.io/?admin). Today is gone from the menu; an old link to Today opens Home. Menu: Home, Spaces, Pages (the control centre's lists, renamed), Outreach, Chats, Quality, Owners, More. Phone bar: Home, Spaces, Outreach, Chats, More (Pages is under More).
- Where we stand (admin_home, migration 288): the goal of EUR 1,000 a month from Premium (now and paying), claims a month for the last three months against the target of 5 (a space counts in the month of its first claim; ours and tests left out), times shown in Google and page views by month for the last six full months, and outreach sent each week from Monday 5 Oct against the target of 10, stacked by way (email, WhatsApp, Instagram, Facebook, contact form) with a switch for All, Already listed, Not listed yet. Every chart has a scale up the left and faint lines across; no up or down labels (his comment: "dont need to know up or down").
- What you could do: four cards (To handle, Get spaces to claim, Pages, Keep pages right), one line per kind of job with its count, each opening where it is done. A red dot: someone is waiting on us. The lines are Next up's jobs, so a line and the place it opens agree; Round 1, Instagram and the other ways come from the Claim plan. The number beside Home counts the red-dot lines.
- Claims a month reads 2, 11, 2 (Sep, Oct, Nov so far) and not the 7, 13, 3 of the mock-up: tests and our own claims are left out.

## 9 Nov 2026: Prices "Your Go" was empty with 6 waiting

Jonathan: "i have no idea how to resolve these 6 prices". All six were first prices sent from Westerwelle Startup Haus Arusha's Owner account, for a page with no prices yet, and the list only took spaces that already had prices. Migration 289: a space is listed when it has prices or a change for it waits, is on its way or failed.

## 9 Nov 2026: a retired page's two steps at once

Jonathan (Phil Coffee Co): "i pressed retire the page, but i want to instantly get what I need to do re remove from sitemap, and redirect". The card said only "Retiring: the sync is taking the page down now" until the sync (every 10 minutes) had run. Now the redirect (old path and city page, with Copy) and the sitemap step show as soon as Retire is pressed, and can be ticked straight away; the sync keeps those ticks when it writes its note.

## 9 Nov 2026: prices in another currency also show euros

Jonathan, on Westerwelle Arusha's prices in Tanzanian shillings: "how would I know otherwise, if in local currency ... could we add in for review ... how much equivalent that would mean in euros?". Price check now shows "about €3.70" under a price in another currency, in every price box (on our page, proposed, added by the owner). Rates: fx_rates (migration 290), how many of each currency make one euro, copied about once a day from ExchangeRate-API's free daily rates by scripts/fx_rates.py in the ten-minute workflow. Only for judging a price: nothing on nomadwise.io is converted.

## 9 Nov 2026: Price check points out prices worth checking, and asks the owner

Jonathan: "if you can point out possible overlaps ... I'd like to automate or make easier a way to check that the prices could be overlapped or incorrect, and then auto go back to the owner with a request to check". A space's prices now open with "Worth checking before a Go" when the prices as they will be (what is there, plus what waits) have: two products that look like the same thing (same length, same kind of space), a price that does not say per day, week or month (and which product it may duplicate if monthly), "Price on request" next to priced products of the same kind, a longer stay cheaper than a shorter one or dearer than paying daily, more than one currency, a price unusual once in euros (a zero too many or few), or the same name twice (app/lib/widgets/price_checks.dart). These are guesses from the words and numbers, worded as questions.
- "Ask the owner to check" (spaces with an owner) writes one message with a question per point, shown to change before Send, and sends it to their Chats (admin_chat_send; they are emailed if they have not seen it within a minute). Their answer comes to Chats.
- Not sent by itself yet: the checks are guesses, and a wrong question to an owner costs goodwill. One tap, after a look. Once we have seen them be right for a while, sending on its own when an owner adds prices is a small change.

## 9 Nov 2026: owner changes show only what the owner really changed

Jonathan (Kopi Club: Cappuccino 750 to 850 LKR, plus Instagram and WhatsApp lines): "most of the time I see a change to the instagram, which i dont know if its accurate or not. as well as the phone number. I just want to know that the change being made is actually one they've done". The Owner account writes Instagram as @name and phone numbers with a space, so the page's link or number looked "changed" on every submission. The owner changes card now compares Instagram by the account name, WhatsApp by its digits, the website without https/www/trailing slash, and prices without spaces and thousands commas. Ones that say the same are not shown as changes; a quiet line underneath names them ("Not changed, only written in a tidier way: Instagram, WhatsApp").

## 9 Nov 2026: Home, tap an outreach bar to see the spaces

Jonathan: "for these bars, if i click onto a particular bar, a modal appears showing me a breakdown of each space contacted, in sensible responsive ux". A bar (or its date) of "Outreach sent each week" opens that week: a box in the middle on a computer, a sheet from the bottom on a phone. It says the week, how many messages, how many of those spaces have claimed or written back, the count by way, the same All / Already listed / Not listed yet switch (starting where the chart was), and one row per message: the space, where, the way and the day, and where things stand now (Claimed, Wrote back, No reply yet, Said no, Put aside, Bounced, Unsubscribed). Tapping a row opens the space's overview. Data: admin_outreach_week (migration 291), counted as Home counts.

## 9 Nov 2026: what we asked the owner leaves "Worth checking"

Jonathan (Westerwelle Arusha, after Ask the owner to check): "once ive asked owner to check for the specific products we are questioning. this worth checking should go no?". Each point now has a key (which check, which products). Sending the message notes the points and the time (price_owner_asks, migration 292; the Westerwelle ask of this morning is filled in from its chat message). Those points leave the yellow box; one line says "Asked the owner about 4 things on 9 Nov, 08:14. Waiting for their answer in Chats", and turns green with "The owner wrote in Chats on ..." once they write after it, with Show what we asked and Ask again. A point not asked yet (new prices, or a change) still shows in the yellow box. Also: the workflow step for exchange rates (.github/workflows/webflow_push.yml) did not reach GitHub with the last upload, so euros cannot show yet; it is sent again.
- 9 Nov (Jonathan, on the email Westerwelle got: "this should be personalised to the person using the owner account if we know it"): the message now starts "Hi <first name>," using the name on the listing, else on the owner's latest claim (Westerwelle: "Hi Witness,"), and falls back to "Hi <space> team," when we have no plain first name. admin_price_ask (migration 292) returns it.

## 9 Nov 2026: every price can say per what

Jonathan, after Westerwelle's owner answered in Chats (dedicated desk, hot desk and private office are all per month, plus a club membership at 50,000 a month): "how can this result into the prices being updated, whether its me or them, and the prices moving to being shown correctly on their live listing". The missing piece was a place to say per what: owners and we could only type it as a note. Now:
- Owner account, Prices: each price has a "Per…" box (hour, day, week, month, year) beside the amount, outlined in gold while a price has none; "Day pass", "Month pass" and the like fill it in by themselves.
- Price check, Edit: "Per" chips (hour, day, week, month, year) under the price.
- Both keep it as the first detail line, "Per month", which is how the pages already say it (Hot desk "Per month" on other listings), so the site shows it with no change to Webflow, and "Worth checking" stops asking.
The way from an answer to the live page: the owner changes the price in their Owner account (a new change waits for a Go) or we press Edit on the waiting change and pick Per month; then Go; the ten-minute website push writes it to the page.

## 9 Nov 2026: currencies on the website

Westerwelle Arusha's six prices failed with "The currency TZS is not set up on the website" until Jonathan added TZS to Webflow's Currencies by hand. Jonathan: "is it possible to review most currencies that we would likely ever have ... and to add them into the currencies CMS, so this doesn't happen again".
- Added and published 95 currencies to Webflow, Currencies: every currency the Owner account offers, apart from ones a listed space is very unlikely to use (for example North Korean won, Syrian pound, Venezuelan bolivar). 112 in all now. Among them the ones listed spaces already need and lacked: AED (UAE, 16 spaces), DKK (Denmark, 10), CZK (Czech Republic, 8), SGD, AUD, RSD, ZAR, TWD, XPF, PYG.
- And so it cannot happen again with any other: the products job (scripts/webflow_products.py) now adds a currency that is missing to Webflow itself, publishes it, and carries on, instead of failing the change. The run's report lists any it added.
- 9 Nov (Jonathan: "for each, i want an i in the top right, explaining the purpose of this card"): each card under What you could do has an (i) at its top right that opens a short note on what the card is for. Also "Add photos: WORX Jawatte House 589" read as 589 photos for one space; it now says "Pages short of photos 589".

## 9 Nov 2026: claim links on nomadwise.io, without a code

Jonathan, on the WhatsApp follow-up to Zest Ubud (https://nomadmaps.io/c/zest-ubud-7cvm): "it looks dodgy that the link has 7cvm on the end. it looks fake". Links now read https://nomadwise.io/claim/zest-ubud: our own address and the space's page name. Jonathan added one Webflow 301 redirect, /claim/(.*) to https://nomadmaps.io/c/%1, and published.
- The code is gone, and what it gave is kept: Outreach still notes who each link went to and how (claim_links), and a page-name link is answered with the latest of those for that space, so the form still fills in the address we wrote to and an open still counts as an answer (claim_link_plain, claim_link_open; migration 293, applied live the same day). Links already sent, with their code, keep working.
- The code also stopped people guessing another space's link. That no longer matters much: the claim form for any space has always been open to anyone, and every claim is checked before it is approved.

## 9 Nov 2026: the message you sent is the one kept

Jonathan, in the WhatsApp box for Zest Ubud: "i want to at least be able to update the message that I will go onto send to the space, so that it can get recorded what I messaged them". The message box locked once WhatsApp (or Instagram, Facebook, the contact form) had been opened. Now it stays editable, with "Changed it before sending? Make this match what you sent, so we keep the right message." What is in the box when "I sent it" is pressed is what Outreach keeps (Outreach cards and the Claim plan).
- His rewrite is now the WhatsApp message for a space that started claiming (claim_looked_wa): it introduces us, says what the page is and what they get, and puts the link on its own line.
- {city} in every outreach message now reads like a place, as our pages name it: "Ubud, Bali", "Canary Wharf, London", "Arusha", instead of Google's district ("Kabupaten Gianyar"). This also fixes the Round 1 email (migration 294, applied live the same day).

## 9 Nov 2026: "Not a person" on a claim look in Outreach

Jonathan, on Fora - Green Park House ("Someone opened the claim page 9 days ago ... from United States ... on a phone"): "I want to have an option where I can ignore this particular one because I don't believe that it was a human ... it just ignores it and removes it off of our to-dos". The claim-look box on an Outreach card now has "Not a person" beside Done for now. It marks the visitors who opened that space's claim page in the last 60 days as machines (bot_visitors, as "Not a person" in Claim journeys, migration 181), so they leave the numbers and never count again, and settles the look so it leaves the to-dos, Home and the Claim plan (admin_outreach_look_not_person, migration 295, applied live). A look by anyone else later shows again. Fora - Green Park House was marked this way the same day.
- 9 Nov (Jonathan: "i dont know what the 1 against home relates to"): the number beside Home counted red-dot lines (one line, "Decide sign-ups and suggestions 4", showed 1). It now adds up what those lines count (4), its tooltip says "waiting on us: the red-dot lines under To handle on Home", and To handle's (i) says so too.

## 9 Nov 2026: the number beside Outreach counts only real replies, and says what it is made of
Jonathan: "the same with the 12 for outreach. i need to be able to easily see". The 12 were old email threads brought in on 4 Oct with the stage "replied" where we had already written last (three set aside as not a fit). The Outreach screen already left those out of its replies to answer; the menu number did not. Migration 296 makes the number use the same rule (they wrote last, not set aside), and adds admin_outreach_menu_parts() so the tooltip lists the parts: spaces that wrote back and wait for an answer, follow-ups come due, spaces that looked at claiming or made an account. On a phone, press and hold Home, Outreach or Chats to read what its number means.

## 9 Nov 2026: reply to a suggestion with the link to their own listing
Jonathan, on The Capsule's owner sending new opening hours: "I want to be able to easily message them back to say, checkout this link to where you can access your own listing to make changes." Each suggestion that came with an email now has "Reply with their own link". It opens a ready email (their first name, what they told us about, and the claim link, or the owner sign-in when the space is already claimed) that can be changed before it goes. Send emails it from spaces@nomadwise.io; "Copy, I send it myself" copies it for your own inbox. Either way it is recorded in Outreach for that space (migration 297 finds or makes the space's contact and gives it the email they wrote from), and the suggestion shows "Replied <date>". Fixing the page and Mark done stay separate.

## 9 Nov 2026: the reply can say we made the change, and that going forward they can do it themselves
Jonathan: "if we can update it for them, and then the reply is going forward, please checkout ...". The reply box now has a switch, on by default: "I have updated their page". On, the email says the page is updated (with its link) and that going forward they can make changes themselves through the claim link (or sign-in when claimed); sending it also marks the suggestion done. Off, it only points them to where they can change it. The Capsule's hours were set to every day 09:00-19:00 and queued for the page.

## 9 Nov 2026: Home loads without "Try again" flashing up
Jonathan: Home sometimes said "The numbers could not be read ... statement timeout" and "Try again" before Where we stand appeared; he would rather see a loading skeleton. Two changes. admin_home() read Google impressions and page views once per month shown (six passes over 260,000 rows each); migration 298 makes each one pass with an index on the day: 2.0 s down to 0.3 s, same numbers. And Home now shows grey card shapes with a moving bar while the numbers come, tries a slow read twice more on its own, and only then says, in plain words, that the numbers are taking longer than usual. A refresh that fails keeps the numbers already on screen.

## 9 Nov 2026: Old replies to settle, one at a time
Jonathan, on his phone: "Ui could be better". The window listed every old reply as a tall card with loose buttons, one card on screen at a time anyway. Now it shows one space at a time: the whole screen on a phone, a window on a wide screen. A header with "3 of 9", a progress bar and a close button; the space, where it is and when they wrote; their message in a grey box (Read the whole email, See all messages); and the choices fixed at the bottom: Invite to claim full width, then Still talking / Done / Not now side by side, with Skip. Deciding moves straight to the next.

## 9 Nov 2026: emails to a line with no page say so; seven old lines joined to their page
Jonathan, on the email to Camp 308: "The link is looking dodgy." The old email line for Camp 308 (Yusep, 2024) was never tied to the space's page, so the email linked to nomadwise.io's home page and a long nomadmaps.io search link. Seven old lines matched a page by their website and were joined with that page's line, every message kept and the other address noted: Camp 308 by IZE, CORE Oldenburg, COSP Glashuetten, Itnig, Jobetter Barsha Heights, KAPTÁR, Workland Fahle; Kelp Ericeira was tied to its page. Lines that cover several pages (Linuxx, ViOS, Yolk House) were left. The email box now shows a note when a line has no page, saying how to join it, instead of sending the long link without a word.

## 9 Nov 2026: outreach emails look right in Spark; claim button back
Jonathan, showing the email to The Capsule in Spark: "Can we make it better?" It came in Times with two long addresses written out. Migration 299: the font is set on the body, a table cell and every paragraph (Spark dropped the outer box's font); the claim link of migration 293 (nomadwise.io/claim/...) and the Owner sign-in make the button again ("Claim your page" / "Open your Owner account"), and a line that only said "Claim your page:" goes; "your page: <address>" reads "your page" as the link; the signature look knows the "Co-founder, nomadwise.io" wording. The Spark paste and the suggestion reply use the same wording.

## 9 Nov 2026: new opening hours reach a live page by themselves
Jonathan: "I can't see the updated opening hours are live on the site yet" (The Capsule). The hours were saved on the space, but a live page only gets a listing sync when a plan or an owner's change asks for one, and that sync wrote hours only from owner content. The Capsule's page was updated and published by hand. Migration 300 asks for a listing sync whenever a live space's hours change, and the sync now writes the space's own hours.

## 10 Nov 2026: the number beside Outreach says who, and opens where to act
Jonathan: "the 1 on the left. when i click into outreach, I can't work out what the 1 is. i want to be able to know how to action that 1". It was Avila Spaces, whose follow-up date (set when its old reply was tidied) had come; Outreach opened on the Plan tab, where it does not show. Now: with a number beside it, Outreach opens on Cards, To do; the top of To do lists who is behind the number ("Avila Spaces: the follow-up date you set has come"), each with Show, which finds its line; the menu tooltip names them too (migration 301 gives the names).

## 10 Nov 2026: Home shows owners each day
Jonathan: "I would like to see daily activity bar chart on users claimed as well as users logged in, users updated info". Under Outreach sent each week, a card "Owners each day · last 30 days": three rows of daily bars over the same days, Claimed (first claim of a space), Signed in (an owner opened their Owner account), Sent changes (an owner sent changes for review), each with its 30-day total. Tapping a day lists the spaces behind each row. Our own team's addresses and test claims are left out. Migration 302 (admin_home_owner_days, read inside admin_home).

## 10 Nov 2026: Publish has its own fast lane
Jonathan, on Hotel AMANO sitting on "Publishing within a minute or two": speed matters, so he can get a new space live and tell the owner straight away. Publish used to ask for the general website push, which shares a queue ("enrich") with the hourly Stripe run and the nightly enrichment and also scores photos, so it could wait behind them. Now Publish also starts "Website publish" (.github/workflows/webflow_publish.yml, migration 303): its own queue, one step, `webflow_sync.py --push-only --publish-only`, which checks the drafts asked for, publishes the listing and its Images entry, and stops. The general push is still started as the backstop.

## 10 Nov 2026: Owner activity reads on a phone
Jonathan, on "What they open" on his phone: "I think this part could be better". Each row was name, bar and figures side by side at fixed widths, so on a phone the bar vanished and the figures ran off the edge. Now each tab is stacked: its name and "3 of 4 owners" on one line, the bar under it, "8 visits · 3 min each" under that; most opened first; a tab nobody opened says "Nobody yet" in grey instead of red. "What they change in My listing" is stacked the same way, the % saved pill kept on the right.

## 10 Nov 2026: the plan step is calmer, monthly first
Jonathan, on step 2 of claiming: the line under the plans ("You pay the price for the country your space is in. Your details come next.") is gone; Premium "stands out a little too much", so its card has a soft red edge and a light shadow instead of a thick red border, a big shadow and the "Make the most of Nomadwise" banner; monthly is now chosen first (yearly keeps "2 months free"), here and in the Owner account's plan panel; and Free reads "Your page, yours to manage. No card needed." instead of "Where every space starts", which made it sound lesser.

## 10 Nov 2026: plan cards back to their look, the same size
Jonathan, on step 2: "do it exactly the same as it is now here, remove bottom small text. make left and right card same size. default monthly". Premium's red border, shadow, "Make the most of Nomadwise" pill and filled button are back as they were (the calmer version of earlier today is undone). The two cards are now level and the same height (Free no longer sits lower, Premium no longer raised). The line under the plans stays gone, monthly stays first, and Free keeps "Your page, yours to manage. No card needed."
- The "Make the most of Nomadwise" pill on Premium is gone too (Jonathan, same day).

## 10 Nov 2026: yearly first, priced per month
Jonathan: "would it make sense to instead have it toggled to yearly, but show the per month price equivalent, and then if the person toggles to monthly it shows the monthly increased cost". Agreed, with the charge said plainly. Yearly is chosen first again; Premium's big price is always per month ($5.75 /month on yearly, $7 /month on monthly), and on yearly the line under it says "Billed $69 once a year. Cancel any time." The struck-through twelve-month price is gone. This replaces "monthly first" from earlier the same day.

## 10 Nov 2026: the Nomadwise badge, put in front of owners
Jonathan: "we are building a brand, getting a strong brand presence" and "a badge, kind of like a as seen on Nomadwise". The Website badges tab (CR-26) already had "Find us on nomadwise.io" (Free) and "Verified by nomadwise.io" (Premium), but only 1 of 4 owners had opened it. Now:
- Plan lists: Free gains 'A "Find us on Nomadwise" badge for your website and Instagram'; Premium's first line reads "Verified by Nomadwise badge, on your page and for your own website and Instagram" (claim page, Get Premium window, Plan & billing).
- The end of claiming shows the badge they will get, and where to find it.
- Emails (Postmark, pushed 10 Nov after taking Postmark's latest copy; earlier versions kept in email_template_versions): "Approved: Free", "Approved: Premium" and "Your page is live" show the badge image linking to their page, with a line to add it to their website and Instagram, once the page is live.

## 10 Nov 2026: yearly prices in whole months, "Save xx%"
Jonathan: "5.75 is pretty random ... that would need to change to the Saving xx%", then "yes lets round". Each group's yearly price becomes 12 x a whole monthly figure: A €144 / £132 / $168 / A$240, B €96 / £84 / $108, C €60 / £48 / $72, D €36 / £36 / $42 (savings 14% to 25%). scripts/stripe_round_yearly.py (workflow "Stripe round yearly prices", run once) makes the new yearly prices in Stripe on the same product, points pricing_groups at them and switches the old ones off; nobody was paying yet. The pill by the switch says "Save 14%" (from the real amounts) instead of "2 months free".
- Group C in US dollars is $60 a year ($5 /month, save 29%) instead of $72: $6 against $7 was too small a gap (Jonathan, same day). Same one-off run; only group C changes.

## 10 Nov 2026: pills, filters and tags have 8 px corners
Jonathan, on Outreach's To do / Waiting / Done pills: "can these tags / filter / pills be consistent with our styling, so i think border radius 8px. and anywhere else within nomadmaps". Every chip (the theme's chip shape, 24 px, and the control centre's, 6 px), Outreach's filter pills (were fully round), the map's filter pills, the small status tags across the control centre and Owner account (4 to 20 px), the "Save xx%" pill and the Chats switch now use 8 px; a number inside a pill uses 6 px. Floating buttons (Search this area, Share) and dialogs keep their own shapes.

## 10 Nov 2026: an outreach email always points at the space's page
Jonathan, on the email sent to Stone Soup: "This looks wrong". Its old email line was not tied to the space's page (the website was written without https://, so the 9 Nov clean-up missed it), so the email said "has a page on nomadwise.io: nomadwise.io" and its button went to the long nomadmaps.io search link. Seven more such lines joined to their page by hand (Stone Soup, ecos Hannover-Süd, Setter Ubud, The Work Loft Silom, myOffice Dubai Marina Plaza, ViOS Autograph, Uncommon Borough). Migration 304: opening an email ties a line with no page to its page by itself when exactly one live page shares its website's domain (joining with that page's line if it has one); and sending, from here or from our own inbox, refuses an email that still has the long search link or the bare home page as the page, saying what to do.
- Links in outreach emails are Nomadwise red and underlined, not blue (Jonathan: "Nomadwise is highlight blue it shouldn't be"; migration 305).

## 10 Nov 2026: changes reach GitHub without a zip
Jonathan: "how can we make it so that each time there is a new zip, that I dont need to download it, and manually add it to github". Claude's workspace cannot push to GitHub (the repository is not attached to the session) and cannot reach Supabase over the network; it can run SQL through the Supabase connector. So a change is queued as a row (public.code_changes, migration 306), the database starts the workflow "Apply changes", which applies the patch, pushes to main and starts the build. Checked on a test repository: several commits, a binary file, a conflicting patch, a damaged one, a workflow file (refused) and a hand upload arriving at the same time. Workflow files are still uploaded by hand. Trade-off told to Jonathan: database-owner access now reaches the code too. Off switch: disable the workflow. docs/AUTO_APPLY.md.
- 10 Nov 2026, evening: the first change sent through Apply changes (this line), to prove the route end to end.

## 10 Nov 2026: every build says how it ended
Jonathan: "if you can spot failures that would be great". Claude can send changes (migration 306) but cannot see GitHub's Actions page. The build workflow gets a last job, report (scripts/report_build.py, migration 307, table build_runs): one row per run with the result of the build and the deploy, and on a failure the step and the end of its log; a failed build pings the founders' phones. The ci-debug branch the build already pushed (smoke screenshots, migrations report, last_failure.log) is the second source. After sending a change Claude checks back about 15 minutes later and fixes a failed build itself.

## 10 Nov 2026: a line with no page gets a clean claim link; several locations get their own email
Jonathan, on the reply to WORX: "this template could be better. the claim link looks dodgy". WORX's line covers four locations, so it has no single page: the email carried the long nomadmaps.io/?claim=WORX%20%28... link, the whole bracketed name twice, and offered to "put WORX on nomadwise.io" although its four pages are live. Migration 308: a line with no page goes by its short name ("WORX"); its claim link is nomadwise.io/claim/worx, which opens the claim form searched for the name and still knows the address it was sent to; when several live pages share the line's website the window switches by itself to a new template, "Several locations: their pages are on Nomadwise", which names the pages and tells them to claim the first and add the others inside the Owner account. The yellow note in the email window now shows the database's own reason when an email would be refused.

## 10 Nov 2026: outreach emails come from Jonathan
Jonathan: "if its a semi outreach email, I'm kind of wanting it to come from jonathan@nomadwise.io bcc spaces@nomadwise.io". "Send from here" in Outreach now sends as Jonathan Heavens <jonathan@nomadwise.io> with a copy to spaces@nomadwise.io; answers go to jonathan@ (no separate reply address). Postmark accepts the address. Automatic owner emails and enquiry emails still come from Nomadwise Spaces. Migration 309; the two help texts and the History note say the new address.
- Later the same day: replies go to spaces@nomadwise.io again (Reply-To), the sender stays Jonathan Heavens <jonathan@nomadwise.io> (Jonathan: "replies back to spaces@ keeping my name as sender").

## 10 Nov 2026: emails to listed spaces share one wording
Jonathan, on the email to Uncommon Borough ("Owner account: a space we know"): "i like how this wording is, and think it could be good on the other variations of scenarios, to reach out to spaces where we have them listed". Migration 310: the same middle ("<space> has a page on nomadwise.io." / "You can now look after the page yourself, for free. Once it is yours, you can keep your opening hours and details up to date, and add your own photos and description, whenever it suits you:" / button / "Please feel free to reply here if you have any questions.") is now in invite_listed, invite_listed_wa, invite_new_page, invite_new_page_wa, reply_already_listed, reply_we_know_you_premium, claim_looked and signed_up; only the opening lines differ. First-contact emails now greet by first name ("Hi there" when we have none) and say who Jonathan is. The wording as it was is kept in outreach_templates_history. Left as they are: reply_listing and forms_app_v3 (not listed yet), reply_fee (they asked about price), follow_up and the two "after our message" nudges (short by design), owner_account_how, reply_several (already this wording).
- Later the same day: the body of an outreach email says the space's short name ("Uncommon Borough", not "Uncommon Borough - Flexible Office Work Space" three times); the subject keeps the full name. Only when the short name is that space's alone: "Fora - Thomas House" stays whole, since "Fora" is many pages. Jonathan: "I think so yes please". Migration 311 (outreach_short_name), 70 lines read shorter.

## 10 Nov 2026: sign-up candidates say how to decide, and the Google finder follows the typing
Jonathan, on "Asked to be listed or suggested" (Estudio Independiente, Llíria): "this isnt working. if i open this and select or try and adjust or type, the auto finder isnt working. also, i have no idea when im going through this section how to assess yes or no".
- The finder only searched on Enter or the magnifier. It now searches by itself a moment after typing stops, keeps the last list in place while Google answers, and leaves out towns, streets and districts (it offered the town of Llíria as a "place").
- When Google has nothing, the window says what that means (a place not on Google Maps cannot go on our map) and offers "It is not on Google: not for the site". Under any list: "None of these is it: not for the site". Both use a new first reason, "Not on Google Maps, or no real address".
- A "How to decide" box heads the list: yes when Google Maps has it at a street address, anyone can walk in or book a desk, and you would send a remote worker there; and a yes is not final (queueing makes a draft, nothing goes on the site until approved).
- Each card has "Our read" (probably not / check before you queue / worth a look) with the reason, worked out from what the form holds: no website or social page, no street address, an address that looks like a home.
- The picked place says when Google lists it as something that is not a place to work ("gym").

## 11 Nov 2026: a claim from the space's own email address is approved by itself
Jonathan, after approving Olga (olga@stonesoup.io) for Stone Soup by hand: "I wondered if it makes sense, for situations where a person signing up is doing so with an email address that is linked to the space, like olga@stonesoup.io if that situation can be auto approved?"
- Why it is safe: an Owner account opens only through a sign-in link sent to the claim's email address, so the page goes to whoever reads that mailbox, and a mailbox on the space's own website address belongs to the space. Owners' changes are still read before they go on a page.
- Migration 312. Approved at once when the page is live, the email is on its website's own address (same, or one level above or below: lisbon.impacthub.net and @impacthub.net), nobody else is the owner on record, that address was never turned down or taken off that page, and (Premium) enquiries are not sent somewhere else. Free claims in start_claim, paid ones in claim_paid.
- Never by itself: a space not on the site yet (its website is typed on the form), a website that is a social page or a site builder's address, free mail, schools and public bodies, and addresses merely found on the space's website (venues.contact_emails holds placeholders such as info@company.com and web agencies).
- The owner gets "the page is yours" at once and not "we are checking"; the thank-you page says so. Jonathan gets a phone ping with the reason; listing_claims.auto_approved keeps it; Owners has a card "Claims approved by themselves" with the last ones and an off switch (sync_settings claim_auto).
- Tried in a transaction that was rolled back: gmail waits; reception@betahaus.de on hamburg.betahaus.de is approved with one email; a second person on the same domain waits; Premium paid from lisbon@impacthub.net goes on; Premium with enquiries to a gmail address waits; switch off and "taken off before" both wait.
- Of the 299 outreach lines with an email on an unclaimed live page, 220 are on the space's own domain.

## 11 Nov 2026: snooze a space in Outreach
Jonathan, on Madeira Friends Hub under "They showed interest" (opened their claim page a day after we wrote): "I would like the option of snoozing this listing ... I don't want to repeatedly send them a message. So I want the opportunity to delay the suggestion, to wait if they try and claim again on their own."
- "Done for now" brought a space back the moment its claim page was opened again. Snooze (migration 313, space_contacts.snooze_until) leaves the whole space alone until a day: off To do whatever they open meanwhile; a claim ends it for good; otherwise it is back that day. 3 days, 1 week, 2 weeks or 1 month. A follow-up date already due moves to the same day.
- A Snooze button on every "They showed interest" card. Waiting says "Snoozed until Wed 18 Nov" and its menu has "End the snooze".
- The look card now says what decides it: "visit 2 in the last two months" and "We last wrote 16 hours ago".

## 11 Nov 2026: the number beside Home is explained at the top of Home
Jonathan: "for Home, i dont know what the 4 relates to" (he asked the same about a 1 on 9 Nov; the answer was behind an (i) on a card below the charts, a scroll away). The number adds up the red-dot lines of "To handle". While there are any, that card is now the first thing on Home, under a red count and the heading WAITING ON YOU, with a line saying it is the number beside Home; it is not repeated lower down. With nothing waiting, Home is as before. On the day the 4 was three sign-ups to decide and Madeira Friends Hub's look at its claim page.

## 11 Nov 2026: "You now manage X" no longer mentions Premium
Jonathan, on the email Olga (Stone Soup) got on approval: "can we also make this one softer, in terms of mentioning premium. I think this will be clear to them when they login. this isn't where to push for a sale", and "I do like the mention of the 'find us on Nomadwise'". The paragraph "When you want more, Nomadwise Premium is €10 a month or €96 a year: ..." is out of the Postmark template claim-approved-free (HTML and text) and out of claim_emails()'s fallback words (migration 314). The badge paragraph stays. Backed up first, pushed to Postmark, read back: no Premium, badge there. Other owner emails that mention Premium were left: they say it where it is the answer (free enquiries used up, the tips), not as a welcome.

## 11 Nov 2026: plain pop-ups keep to a readable width
Jonathan, on "Approve for nomadwise.io?": "can this approve modal be thinner, its too wide i think". A Flutter AlertDialog is as wide as its longest line, so any pop-up whose body is a paragraph ran the whole width of a wide screen. Not only this one: 37 pop-ups across the app had a body with no width of its own (24 plain text, 8 columns, 3 text fields, 2 scrolling). Each is now wrapped in DialogBody (theme.dart), at most 480 wide, so the window is about 530. Phones are unchanged. The 44 pop-ups that already set their own width (SizedBox) are untouched.

## 11 Nov 2026: pages on their way show how far they are, and can go live in one press
Jonathan, on the green boxes under Pages > In Webflow: "how will i know when these are available to be published. usually im just waiting for it to be published. if there is a way to have a loading bar, or something that gives me clarity on where things are standing, and that it can auto update. im just thinking in what scenario would i do something other than publish button".
- Each box now has a bar and the step in words ("Building the page in Webflow: 2 min so far, usually 2 to 4") and what comes next. Past seven minutes it says it is taking longer than usual and is tried again by itself. A draft whose Publish was pressed has the same bar ("Going live").
- The list updates by itself: while a page is being built or going live, its state is read every ten seconds (a small read of those pages only, websiteStates), and when one arrives the lists are read again and a line says "X is built and checked: ready to publish" or "X is live on nomadwise.io". The moon icon and "Pull down to refresh" are gone.
- The approve window has three answers: Not yet, Approve only, Approve and publish. "Approve and publish" sets website_publish_requested_at with the approval; scripts/webflow_sync.py already publishes a draft whose Publish was asked for as soon as it has built it and it has passed the check, so no script change. A failed check leaves it as a draft, waiting, as before. Undo clears both.
- When would he not publish: only when the check finds something (it then waits anyway) or he wants to look at the draft in Webflow first; "Approve only" is for that.
- The window's words were out of date ("within about ten minutes", "you then add the words in Webflow and publish"); they now say what happens.
- Later the same day: approving always publishes. Jonathan: "i was just thinking if its able to just go ahead and publish, unless there is an error". The approve window is back to two answers, Not yet and Approve and publish; "Approve only" is gone. A page whose check finds a problem is not published and waits under In Webflow with what to fix, as before. Drafts approved before this keep their Publish button.

## 11 Nov 2026: an enquiry can say "I also need somewhere to stay"
Jonathan, on Alessandro's enquiry to Coworking Space H24 (a desk in January, and "do you also have private rooms to stay or any convention with hotels"): "I'm just wanting to consider if there's a way we can systematically accommodate this and build this in. Don't know if it could be part of the coliving plan"; not by ringing round ("of course I'm not interested in ringing around or researching"); commission "could be integrated within the owner account"; "we will be planning to add lots of coliving spaces".
- The plan is in the project doc listings/2026-11-11-stay-enquiries-plan.md: (1) count them, (2) "has rooms" on a space and the nomad's confirmation email suggesting the listed spaces with rooms in that place, with the coliving plan, (3) owners opt in to stay enquiries and confirm bookings in the Owner account, billed through Stripe, once there are owners to use it. Only step 1 is built.
- Step 1 (migration 315): enquiries.wants_stay. A tick "I also need somewhere to stay" on the app's own enquiry form; the pop-up import reads the same tick from the Webflow form once that form has a checkbox whose name has "stay" in it (not added: the pop-up is a Webflow form and changing it changes the public site). The enquiry card says "Also asked about somewhere to stay", and Enquiries has a line "Somewhere to stay: N of the last M enquiries (90 days) also asked for it."
- Nothing is guessed from the message: a word search for "room" also caught a team asking for private offices. The two who asked in their own words this week (H24, SOKKOOL Coliving) are marked by hand, so the count starts at 2 of 14.
- Where it stands today: 23 live pages are a place to stay by name (8 coliving, 15 hostel, resort, hotel or villa) in 12 of 92 places, and none has an owner in the Owner account.

## 11 Nov 2026: an enquiry can be passed on by WhatsApp
Jonathan, on Coworking Space H24 (no email anywhere: its website is an Instagram page, so "Check the emails" stayed grey), after finding their number and saving it in the pass-on window: "need to have a button that provides a draft message to whatsapp".
- Under the number in "Step 1 of 2" there is now "Send it by WhatsApp" (once the number starts with a country code). It opens a window with the enquiry written as a WhatsApp message, editable, and "Open WhatsApp". Nothing is sent by us: WhatsApp opens with the words and he presses send there. Back in the window he presses "I sent it"; only then does the enquiry leave the list ("Not sent" leaves it waiting).
- The message carries the nomad's name, email and phone, because a WhatsApp reply does not reach the nomad by itself the way an email reply does, and asks the space to reply to them directly. An unclaimed space also gets the free claim link, as in the email.
- The nomad's email is the usual one in plain words, saying "by WhatsApp, and asked them to reply to you directly" in place of "their reply will come straight to your email address".
- Migration 316: enquiry_whatsapp_text, admin_enquiry_whatsapp_draft, admin_enquiry_passed_whatsapp (passed_to "WhatsApp +66 ..."; the message is kept on the space in Outreach as enquiry_passed_wa and the contact moves to Contacted). The pass-on list now carries the number kept in Outreach, so the box is filled in the next time.
- Tried on H24's enquiry in a transaction that was rolled back: draft, passed, Outreach line and the nomad's email all as described; nothing was kept or sent.

## 11 Nov 2026: the "somewhere to stay" tick is on the pop-up, and the nomad gets a link to places to stay
- The tick on nomadwise.io. Jonathan: "yes, add the tick". A checkbox named "Somewhere To Stay" (label "I also need somewhere to stay") in the Research Form on the Coworking template, above the terms checkbox, with the same styles as the other two. Added through the Webflow connector and published at 16:01 UTC; only the Coworking template had changed since the site's previous publish at 15:52. Element fa235bd0-5959-b04d-dc5b-2e55dca87061. Undo: delete it and publish.
- The link (migration 317). Jonathan asked that the fallback link be "relevant to where they are looking, and its fluid and doesn't damage our overall brand", and that the commission be said "in a more fluid way, where the user will think 'fair enough'". Of three wordings he chose the first ("i like 1"): "You also asked about somewhere to stay. Here are places to stay near {space}, on a map with prices. [See places to stay nearby] If you book through that link, the booking site pays us a small commission. It costs you nothing extra, and it helps keep Nomadwise free to use."
- Relevant: the map opens around the space they asked about (its own coordinates), through Stay22, the partner already on the region pages, campaign enquiry-<region slug>. No dates: the pop-up has no date field.
- Fluid: two sentences in the email they already get, body size, no banner. Only when they ticked the box, and once: in the first email about that enquiry ("We have your request", or "Your request has been sent" when it goes straight to the space), not again when it is passed on.
- Brand: the link is short and on our own address, nomadmaps.io/stay/?to=<lat>_<lng>_<region slug>; app/web/stay/index.html sends the person on to Stay22 and to nowhere else (the three parts are checked). The same sentence about the commission is on that page. One place to change if the partner link ever changes.
- Postmark templates enquiry-received-nomad and enquiry-sent-nomad carry the block (email_templates, pushed by hand after the migration). The plain words the functions keep as a fallback carry it too.
- Tried in a transaction that was rolled back: a ticked enquiry to H24 sends the first email with the link; the pass-on email does not repeat it; an unticked one has nothing; a space that gets it directly has it in "Your request has been sent".
- Not done: the sales feed does not yet know the campaign prefix "enquiry-" (it knows region- and location-); the "has rooms" suggestion of our own spaces waits for the coliving plan.

## 11 Nov 2026: passing on by WhatsApp shows the customer's email
Jonathan, with the WhatsApp window open on Alessandro's enquiry to H24: "how do i know the customer will receive the text i want", then "i just want to be able to see what will be sent". The email route has "Check the emails"; the WhatsApp route showed only the message to the space and sent the customer's email unseen. He passed H24's on by WhatsApp at 16:47 UTC anyway (the first real use: passed, kept in Outreach, Alessandro emailed).
- The window now has two numbered parts: 1, the WhatsApp message to the space; 2, "Email {first} that it has been passed on" with who it goes to, the subject and the words, in a box he can change. It is sent as written there when he presses "I sent it". Unticked, no email goes and the box is hidden.
- If the email's words cannot be read when the window opens, the tick is off and greyed with a line saying so, so nothing is ever sent unseen.
- Migration 319: enquiry_nomad_whatsapp_email (the wording in one place), admin_enquiry_whatsapp_draft returns it, admin_enquiry_passed_whatsapp takes the subject and words (six arguments; the four-argument one is dropped, an app still open from before lands on the new one).

## 11 Nov 2026: a ping when an owner takes a website badge, and "Took a badge" on Home
Jonathan: "can we make it so that I receive a notification whenever anyone downloads the website badges. and that this is recorded within the dashboard summary".
- An owner takes a badge two ways in the Owner account: "Copy code" (for their website) and "Download media pack (ZIP)". Both were already steps in Owner activity (badge_copied, badge_pack); nobody had pressed either before today.
- Migration 318: a trigger on owner_activity pings the phone, "Badge code copied: {space}" or "Badge pack downloaded: {space}", with which badge or which pack. One ping per owner per kind an hour (an owner copying three styles is one ping). Our own team is left out. The Owner account now sends these two steps at once, not with the next batch 15 seconds later.
- Home, "Owners each day": a fourth row, "Took a badge", counted per space per day like the other three; tapping a day lists the spaces.
- Not covered, because nothing tells us: someone saving the badge image straight off one of our emails or pages.
- Tried in a transaction that was rolled back: three copies and one pack by one owner gave two pings; Home showed the space under today.

## 11 Nov 2026: a note on pushing Postmark templates after a migration
pm_templates_backup() copies Postmark's version over email_templates ("Postmark is where edits are made"). So when a migration has changed email_templates, push first (pm_template_push(alias, true)) and back up after. A backup in between puts the old words back, and the push then sends the old words with a 200. This happened with migration 317 on the day: the two rows were put back by hand, pushed, and the backup after read both back from Postmark with the new block. The nightly backup would do the same to any migration left unpushed overnight.

## 11 Nov 2026: an enquiry passed on by WhatsApp counts as WhatsApp on Home
Found while recording Jonathan's Instagram message to H24 ("I also messaged H24 on IG, through my phone", logged on their contact with admin_outreach_log_message; the words were not kept). The pass-on of migration 316 saved its Outreach line under the subject "WhatsApp: an enquiry passed on", and Home's "Outreach sent each week" tells the ways apart by that word alone, so it would have counted as an email. Migration 320 makes the subject the plain word "WhatsApp"; H24's line was corrected by hand on the day.

## 11 Nov 2026: a page's address uses the site's country name, not Google's
Jonathan, on three SwissOffices claims in Istanbul: "These spaces are in Turkey, but the listing is trying to add Türkiye what shall I do to keep things consistent". The pages were already filed under Istanbul, Turkey, but their address was going to be turkiye-istanbul-swissoffices, beside the live turkey-istanbul-ofis-voyvoda. A space made from a claim or from Google carries Google's country word on the venue (Türkiye, Czechia, Cabo Verde, United Kingdom), and country_of() in scripts/webflow_sync.py took that word before the site's own (Turkey, Czech Republic, Cape Verde, England).
- country_of() now takes the Region's Country on the site first, then the word on the venue (for a region new to the site), then Google's address. Live pages already follow the site's word almost everywhere (cape-verde 16 of 16, england 186 of 186, czech-republic 5 of 7), so this is the existing convention made the rule. A live page keeps its address; only pages not built yet are affected, and a proposed address under the old word is redone by pick_slug.
- The three SwissOffices venues (all queued, none built) were set to country Turkey by hand on the day.
- Left as is: the venue's own country word in the control centre and Nomad Maps still shows what Google says for other spaces; two live Prague pages keep czechia-prague-...

## 11 Nov 2026: three SwissOffices pages named by building; addresses fold the Turkish dotless i
Jonathan agreed to name the three Istanbul SwissOffices pages apart ("Yes but do I need to find out what area each is for"). He did not need to: the addresses are on the claims and on Google, and swissoffices.com names its own sites. Named after their own location names, not the district, because their site lists a separate "Levent" site as coming soon, which a "SwissOffices Levent" of ours would have collided with.
- Beşiktaş (Yapı Kredi Plaza, Block C, floor 17, Levent): SwissOffices Yapı Kredi Plaza, turkey-istanbul-swissoffices-yapi-kredi-plaza.
- Şişli (Astoria, Block A, floor 8, Esentepe): SwissOffices Astoria Kempinski, turkey-istanbul-swissoffices-astoria-kempinski.
- Ümraniye (Exen Istanbul Residence, floor 12, Tantavi): SwissOffices Exen Residence, turkey-istanbul-swissoffices-exen-residence ("Exen Residence" as their own page text says, so the heading does not read Istanbul twice).
- Set by hand on the venues (name and website_slug_override) and on their Outreach lines; all three were queued with no page built. Their website links were left as the owner gave them: the claim note asks for swissoffices.com/en as the official website.
- slugify() in scripts/webflow_sync.py now turns the Turkish dotless i into i (Yapı gave yap-kredi, Kadıköy gave kad-koy), and Polish l and Croatian d likewise; these letters have no accent to fold away.

## 11 Nov 2026: a claimed space's new page is made with the owner's mark already on it
Jonathan, on the SwissOffices pages just after they went live: "where I know they are claimed pages, this 'is this your business' section shouldn't be there". The claim banner is hidden by the owner's mark ({"claimed": true} in Nomadwise Offers), and a new page got the mark from owner_marks() about a minute after it went live (Exen Residence: live 22:03:35 UTC, mark published 22:04:23; his screenshot is from 22:04). A space claimed before it had a page is now created with the mark in its fields (listing_has_owner asked just before create_listing in scripts/webflow_sync.py), so there is no such minute. owner_marks() still runs as before and covers claims made after a page exists.
- Checked in Webflow: both live SwissOffices items carry {"claimed": true} and were published after it. Not seen on the live pages themselves (the site could not be opened from the session, and his computer's browser was asleep).
- Not known from here: whether the newer banner block (class claim-banner, attribute data-claim-banner, "Is this your business? Claim your free listing ...") has the same "Nomadwise Offers is not set" condition as the older claim note (docs/OWNER_ACCOUNT.md). The connector shows only an element's plain visibility, not its conditions, and no custom code on the template or the site hides it. If it still shows on a claimed page after a refresh, that condition is what is missing.

## 12 Nov 2026: an approved page that is waiting says what for
Jonathan, on SwissOffices Yapı Kredi Plaza at 05:58: "This is still like this". Since the evening before, its card under Pages > In Webflow had read "Building the page in Webflow: 417 min so far, longer than usual. It is tried again by itself within ten minutes ... Nothing for you to do". It was not being built: it has two photos and a page needs three (website_prepared.error needs_photos), and the bar added on 11 Nov took no notice of that.
- An approved page with an error now shows, in place of the bar: "Waiting for you: this page needs one more photo." (or its address is already used), the reason as the sync wrote it, the button that settles it (Add photos, Change the slug), and "Once that is done it is built, checked and goes live by itself, within about ten minutes."
- Such a page is no longer watched every ten seconds: there is nothing on its way.
- The section's line says so too: a page that cannot be built yet says here what it needs.
- How it came to be approved with two photos was not followed up: the Approve button counts the larger of the pasted photos and the count the sync last wrote.

## 12 Nov 2026: saving the missing photo starts the build; a page moved to a new Location takes its heading along
Two things found while putting SwissOffices' own details on their three Istanbul pages (their email of 11 Nov, "SwissOffices owner verification", and Jonathan: "Ideally I would like photos and info used from their website based on their email").
- SwissOffices Yapı Kredi Plaza got its third photo at 05:06 and was still not built twenty minutes later. The website run is started by the database (nudge_website_sync); GitHub's ten-minute schedule comes round every few hours. The trigger skips "the sync's own writes", an update that changes website_prepared with status and approval unchanged, and the control centre's Add photos save is such an update (photo list and website_prepared in one save). So the save that unblocks a page started nothing. Migration 322: a save that changes the photo list is never taken for the sync's own. The run was started by hand on the day (nudge_github()).
- SwissOffices Astoria went live under Levent; it is in Esentepe, Şişli (the owner's email and Google agree). A live page given another Location kept its old heading ("... in Levent - Istanbul"): the step that sets a Location on a live page wrote only the Location and its label. It now also rewrites the heading, but only one this sync made itself (the heading equals what h1_label() gives for the page's old Location, or for none); a heading written by hand is left alone.

## 12 Nov 2026: SwissOffices' three pages carry their own details, photos and links
SwissOffices wrote to spaces@ on 11 Nov ("SwissOffices owner verification", from swissoffices@gmail.com, signed info@swissoffices.com): use the official location pages for details and photographs, put each location's own URL as the website link, public contact info@swissoffices.com and +90 212 317 47 47, Astoria is in Şişli and opened on 1 September 2026. Jonathan: "Ideally I would like photos and info used from their website based on their email, so we can have good Nomadwise URLs for their spaces".
- Website links: each page links to its own location page (swissoffices.com/en/locations/astoria-kempinski, /yapi-kredi-plaza, /exen-istanbul).
- Description and photos went on as the owner's own content (venues.owner_content, then the usual listing sync), not as a founder's page upgrade: the control centre refuses a founder's description on a page with an owner, and these are the owner's words and pictures to change in the Owner account. Set by hand in the database, not through an owner draft, so SwissOffices did not get "Your changes are on the page" for changes they never submitted. Five official photos a page; the sync copied them to WebP and Webflow took them.
- The descriptions are ours, written from the facts on their location pages (floor, building, what is offered, metro, what is nearby). No prices, availability or access hours: their claim note asks to confirm those with them first, so "24-hour access" from the Astoria page was left off and the text says to send an enquiry. No phone or email in the text either; an enquiry goes through the page.
- Astoria moved from Levent to a new Location, Şişli (turkey-istanbul-sisli); its heading and photo captions now say Şişli.
- Contact: the Outreach lines carry the phone number; "you@company.com" (a form placeholder the contact finder picked up from their website) was taken off the Exen line and both venues' contact emails set to info@swissoffices.com. The finder still accepts such placeholders: not fixed.
- Not seen by eye: the photos could not be opened from the session (their site and the Webflow image addresses both refused the fetch), so Jonathan was asked to look at the three pages. Opening hours on the pages are Google's (weekdays 8:30 to 18:00).
- Names kept as they were (SwissOffices Astoria Kempinski, SwissOffices Exen Residence); their email says "SwissOffices Astoria" and "SwissOffices Exen Istanbul".

## 12 Nov 2026: "Their Owner account" shows the whole account; Premium shows Instagram and WhatsApp waiting to be added
Jonathan, after SwissOffices claimed three Istanbul spaces on one address: "whats the best way to see the owner area as they see it when they login, i want to see how the join account works, where they can see the multiple spaces". The founders' preview loaded the one space only, so All locations and the other spaces in the name menu never showed.
- The preview now loads every space on the same owner's address (migration 323, admin_owner_view_group) and opens where the owner lands: All locations, with each space's last 30 days (admin_owner_locations, the owner's own numbers). The name menu switches between them. One space, or Team edit: as before.
- The state chips (Claimed, Premium, the two waiting states) still apply to the space the preview was opened from; the others show as they are. "Edit for real" opens the space on screen.
- Still a preview: nothing is saved and nothing counts as a visit by the owner. Add a location only says where the owner would go.
Same sitting, on the listing's links row: "in claimed there are whatsapp and instagram greyed out. premium view doesn't show anything, maybe it should show the badges, but something different, as if to say these are unlocked, you can now add them".
- On Premium, an Instagram or WhatsApp not filled in yet now shows as a white circle with a red edge, the icon faint in its own colours and a small red plus. Pressing it opens Links and contact. Filled in, it is the normal circle; on a free page, the grey locked circle as before.

## 12 Nov 2026: the Owner account carries the real logo; "Why add a badge?" is neutral; Team edit shows the owner's other spaces
Jonathan, looking at SwissOffices' account through the preview.
- "with the nomadwise for spaces in the top left, is this visible by the owner? shouldn't it be in line with our brand guidelines ... our nomadwise and logo there as well". Yes, owners see that header, and it was the name typed in red. It is now the logo itself (round mark and "nomadwise.io") followed by "for spaces", in the Owner account's header and on the sign-in link screen. The picture is app/assets/brand/logo_full.png, made from the email logo (app/web/email/nomadwise-logo.png) with its grey background taken out and the round mark laid in from logo_mark.png; 324 by 96, shown 30 high. The typed name is the fallback.
- "on the 'Why add a badge' I think the colour theory is wrong here, with the red container". The box was the light red tint, which reads as a warning. Now light grey with a hairline edge, and the five points have green ticks in place of dots. Red tint stays for labels and the selected menu item (house rule).
- "i went here on one of the swiss office spaces. I couldn't see the multiple spaces available. is this the same for them?" (Team edit, name menu: one location). Not the same: the owner has all three. Team edit now lists the owner's other spaces in the name menu and All locations as well, opens on the space asked for, and stays on the space being edited after a save.

## 12 Nov 2026: SwissOffices' photos in the Owner account point at our own copies
Jonathan, in the preview of SwissOffices Astoria: the photo grid was five empty grey tiles ("they should be able to see the photos as they are on the live site here right?"). The live pages were fine. The owner's photo list (owner_content.photos, set by hand that morning) held the addresses on swissoffices.com, and their site does not let another website's page load its pictures, so the Owner account (theirs too, not only the preview) drew blanks.
- The three lists, and website_photos, now hold the WebP copies the website run had already made in our web-photos storage (the same pictures the live pages show, same order). No sync was asked for; a later save by the owner sends the same copies to the page again.
- For next time: photos put on for an owner by hand go in as our own copies (or are uploaded), never as links to the owner's website.

## 12 Nov 2026: 8 px corners across the Owner account, pop-ups included; "Unlock with Premium"
Jonathan, on the "Change your location" pop-up in Settings (big round corners, pill buttons, a round text box): "remember for border radius px8".
- Why it happened: a pop-up is drawn above the page, outside the theme the Owner account wraps its page in, so every pop-up there fell back to the app's own rounder look. And that theme's buttons were 4 px, its boxes 6 px.
- All nine pop-ups in the Owner account now open through _ownerDialog, which carries the page's theme: 8 px corners on the pop-up, its buttons and its boxes. siteButtons() gained a pop-up shape (8 px) and the Owner account now asks it for 8 px buttons and boxes.
- Stray corners in owner_screen.dart brought to 8: every 10, 12 and 16 (cards, the page card, lock boxes, the Get Premium window, notes), and the 6 on our own chips and the Performance period buttons. Left as they are: round counters (9 and 11 on 18 and 22 px circles), the colour key squares (3), the map label (4), the progress bar, the "Main photo" label and the tag pills drawn as the live page draws them.
- Not touched: the claim form (claim_screen.dart) still uses 16 px corners (_corner). Asked Jonathan.
Same sitting, Promotions and events on a free page: the button "Get Premium" now reads "Unlock with Premium" (his words). It goes where it went before, to the upgrade form.

## 12 Nov 2026: the Get Premium window names the price; no more "day pass"; the claim form is 8 px
Jonathan, on the window's price line ("Premium: about the price of a day pass a month"): "i dont know if i like the reference of a day pass, because this varies quite a lot. so if we make it just clear on what the pricing is, and that they can cancel at anytime". He had been shown four wordings; this is the plain one.
- The window is opened from inside a space, so its country is known. It now reads "Premium is €6 a month, or €60 a year" (that space's own price and currency, from pricing_for), then "Pay monthly or yearly, and cancel any time." The line under it is unchanged ("Nothing is charged until you confirm...").
- The price is fetched when a free space is shown, so it is there when the window opens. When it cannot be read or the country is not in a pricing group: "Premium is a monthly or yearly subscription" / "Cancel any time. Your price is on the next page." Never another country's figure (the rule of October stands).
- The same phrase went from the two other places the app could show it: PricingChoice.fromWords with no country ("around a day pass a month") and Plan & billing's last-resort "€96 a year" (a fixed figure, wrong for most countries) both say "price shown before you pay".
- Not changed: the outreach letters in the database still say "around a day pass a month" when a space's country is unknown. Asked Jonathan.
On corners, "its whichever carries continuity throughout nomadwise": 8 px is what nomadwise.io and the Owner account use, so the claim form went from 16 to 8 (its one _corner setting, three stray 10s and 14s, and its one pop-up, now opened in the form's own style).

## 12 Nov 2026: "around a day pass a month" gone from the Get listed page and the outreach letters
Jonathan: "can you change where the other references mention around a day pass a month" (after dropping it from the Get Premium window the same morning).
- Get listed page on nomadwise.io (/list-my-coworking-space-on-nomadwise), four sentences and the search description, reworded in Webflow through the connector. No figure, as before (the country is not known there): "Nomadwise Premium is paid monthly or yearly, and you can cancel any time"; "A free page stays free. Premium is paid monthly or yearly, you can cancel any time, and there is no commission."; "Nomadwise Premium, a paid plan you pay for monthly or yearly and can cancel any time."; the "What does it cost?" answer now says the claim form shows the exact price "before you pay". Staged in Webflow; it goes live with the next site publish, which was left to Jonathan's yes (a publish puts everything staged on the site live).
- Outreach letters (migration 324): with no country known, {price_words} is "a monthly or yearly fee, shown on the claim form before you pay". With a country it is the real price, as before.
- docs/GET_LISTED_PAGE_REPLACE.md and docs/OUTREACH.md say the same.
- Offered, not done: a price range on the Get listed page ("between €4 and €15 a month, depending on your country"), which would name figures without the "from €4" bait.

## 12 Nov 2026: an owner's message in Inbox & support is also emailed to spaces@
Jonathan: "is it possible for the owner to be able to send me a message, which will be sent to me, where I'll get a notification in my inbox"; the inbox: spaces@nomadwise.io.
- Owners could already write there; it went under Chats with a phone ping (who, not what). The message box is hidden in the founders' preview, which is why it looked absent.
- Migration 325: owner_chat_send also emails spaces@nomadwise.io, subject "New message from <space>", with who wrote, the message and "Answer in Chats" (nomadmaps.io/chats/). Reply-To is the owner, so a reply from the inbox reaches them, but is not kept in the chat; the email says to answer in Chats to keep it together.
- Tried as SwissOffices' owner inside a rolled-back transaction: the email row was written with the right subject, body and Reply-To; nothing was sent or kept.
- Same morning, with his yes: the Webflow site was published (07:55 UTC), putting the Get listed page's new wording live.

## 12 Nov 2026: the Get Premium window's button reads "Unlock with Premium"
Jonathan, on a screenshot of the window ("Add your Instagram and WhatsApp"): 'button "Unlock with Premium'. It read "See the Premium plan". Same words now as the button on Promotions and events. It still opens Plan & billing, where the price is shown before anything is charged; nothing else in the window changed.

## 12 Nov 2026: the two website badges sit side by side on a computer
Jonathan, on the Website badges tab in the preview: "on desktop, these can be side by side I think". The two cards (One line, Square) were 320 px each in a Wrap, and the panel beside the page preview is narrower than two of them, so they stacked and left the right half empty.
- Each card now takes half the panel when both fit at 250 px or more (the one-line badge is 212 px wide), up to 320 px as before. Narrower than that (phones), one above the other, unchanged.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 12 Nov 2026: "What does this show?" on Emails (migration 326)
Jonathan, on the Emails page: "can we add something in, like an update analyse, or a what does this data show. when I'm looking at this information, I'm thinking 'okay cool, but what does this mean', so my next thought is to copy and paste screenshots to show you to analyse. but if we can streamline this then lets do it"; then "I want to know what the data is showing, and what action or actions to take to improve it or upgrade it ... so I can iterate through this".
- A box at the top of Emails, "What this shows, and what to do next". One button sends the page's counts to Claude (the key already in the Vault, the same route as the price-list reader: pg_net out, the page asks every two seconds) and shows a headline, what the numbers show, one to three actions (what to change, why, which number to watch) and what cannot be said yet.
- For going round again: each read is kept in admin_reads with the numbers it was made from. "Update the read" tells the next one the previous numbers and actions, so it can say what moved; a line for "What have you changed since this read?" is passed on too.
- Counts only: no space names, owner names, addresses or subjects leave the database (admin_read_data builds what is sent).
- One read per period (30 days, 90 days, everything). Founders only; 40 reads a day at most.
- Written as a widget of its own (widgets/admin_read_card.dart) with the page named in the call, so another page needs only its own numbers and a note on what they mean in admin_read_data / admin_read_ask.
- The first try (through the connector, on the last 30 days) came back sound but soft: it praised the claim emails on sign-ins that would have happened anyway and two of three actions were "wait" or "look at". The instructions now say to start with where most owners are lost, to judge each email by what it is for, and to give at least one change to make now and at most one "wait".
- The view he asked for, the same day: "I want it to be a balanced view, considered, its okay if theres no premium, as I would expect this to be the case because of there not being enough volume. having said that, I could also consider the notion of hyper focusing on satisfying each early space that signs up, to figure out exactly what they want, and solve their problem". So the instructions say: judge the stage from the numbers (under about 50 of an email sent is early); while early, no Premium is expected, said once at most, in the caveat, never the headline; while early, writing personally to a small group of owners (ten or fewer, named by email and step, with what to ask and which step to tap to see who) comes before changing an email; cover what is going well as well as what is weak.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 12 Nov 2026: the first hello to listed spaces, shortened; and its signature (migration 327)
Jonathan, sending Round 1 from his phone: "Is there a way of possibly shortening this email template, but maintaining the quality and tone of the content". Emily gave three lengths; he took the shortest and reworked it himself. Template invite_listed (changed in the database through the connector, the earlier wording kept in outreach_templates_history), about 62 words from about 97:
"I am Jonathan, one of the founders of Nomadwise, where remote workers look for great places to work from. We wanted to let you know that we have a page listed for you, which you can check at: {page_link}" / "There is nothing you need to do. If you would like to, you can look after and update your page, for free. {claim_link}" / "I'd be happy to answer any questions, just reply here."
- His rulings on the way: "great" places, not "good"; not "has a page with us" (sounds as though they had signed up); not "We put it together from public information" ("it suggests we have been invasive"); and, since "most of these spaces never chose to be listed", the email says there is nothing they need to do before it says what they can do.
- "With the Kind regards and the Jonathan Heavens it should be per our email signature": "Send from here" drew an older signature (a thin line, "Co-founder . Nomadwise.io"). Migration 327 makes it the agreed one of 6 Nov: "Kind regards," / Jonathan Heavens in bold / "Co-founder, nomadwise.io" in red, no line.
- Not changed: the other eight Outreach templates, two of which (invite_new_page and its WhatsApp version) still say "We put it together from publicly available information". Asked Jonathan.

## 12 Nov 2026: from our hello, the claim page has no plan step
Jonathan, after shortening the hello ("you can look after and update your page, for free"): "What about the claim page though, we say free in the email, and then it points half to premium. You think that's fine?" It was not: the claim link opened on step 2 of 3, the plans, and on a phone Premium came first with its price and the only filled button. He chose the first of two options ("Yes build the first option"); the other was to keep the step and put Free first.
- A visitor from our own hello (from=email or from=whatsapp, which is every nomadwise.io/claim/<space> and nomadmaps.io/c/ link) goes from the space straight to Your details on Free. Two steps, labelled "STEP 1 OF 2" / "STEP 2 OF 2". The line above the form says "Free to claim. No card needed." where it said "Your plan: Free". Back from Your details goes to the search, not the plans. If they pick another space they still get no plan step.
- Premium is offered afterwards, in the Owner account (the locked parts and "Unlock with Premium"). Nothing in the claim offers it to these visitors. He expects no Premium at this volume; the aim is claims.
- Unchanged for everyone else: the pricing page, the Get listed page and the listing pages' own claim links (from=pricing, from=/coworking/...) still show both plans.
- Step events carry "_free" on the end for these visits (link_matched_free and so on), so the two routes can be told apart in the numbers.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 13 Nov 2026: "My own inbox" hands over the whole email
Jonathan, sending Round 1 from his iPhone (screenshot of the Spark draft): "When I'm selecting my own inbox, the content isn't moving across. If I paste it misses out the end and the unsubscribe is above the default spark signature. Please could you fix".
- What was happening: the draft opened with the address and subject only, for the designed email to be pasted in (since 10 Oct); the pasted email stopped at "Kind regards," with the name left for Spark's own signature (since 31 Oct); and Spark puts its signature under everything, so the unsubscribe line sat between "Kind regards," and the name. With "No signature" chosen in Spark the email simply ended at "Kind regards,".
- Now the email is whole wherever it goes: "Kind regards," / Jonathan Heavens / Co-founder, nomadwise.io (the agreed signature of migration 327 in the designed version), then the unsubscribe line last. Spark's own signature is set to "No signature" for these. This reverses 31 Oct ("it shouldn't include my signature if I'm going to copy and paste it into spark") because of the order problem above; on a computer, where Spark was adding his signature, he now chooses "No signature" there too or it shows twice.
- On a phone the draft carries the whole email as text, so nothing has to be pasted. The designed version (the button) is still on the clipboard: select everything in the body and paste over it. On a computer nothing changes in the steps: the draft opens with address and subject and the designed email is pasted in.
- The window's words after the draft opens say which address to send from (jonathan@nomadwise.io; his draft had come up as hello@nomadwise.io) and to set "No signature".
- Not seen on a screen from the session (no local Flutter); the build is the compile check.
Later the same night: the phone's text draft went. Jonathan, on the first one (bare text, the two links and the unsubscribe address written out in full, and Spark's own jonathan@ signature under ours): "Try again this looks not good". Asked which signature the hello should end with, he chose the designed one (as in the test email he approved: name in bold, "Co-founder, nomadwise.io" in red, the small grey unsubscribe link last) over his Spark signature (the one with the palm tree and links, which would have meant the unsubscribe link becoming a sentence).
- So a phone works as a computer does again: the draft opens with the address and subject, and the designed email, now whole, is pasted in once. Spark is set to "No signature" for jonathan@nomadwise.io so his is not there twice.
- A mail app can be handed a designed email only by pasting. Sending it straight from Nomad Maps through his own mailbox (no paste, no Spark) would need the mailbox's password kept in Supabase and a small sending function; offered, not built.
- 13 Nov, after the first good draft (sender jonathan@nomadwise.io, the designed email pasted whole, no second signature): he had added spaces@nomadwise.io as Bcc by hand ("Added spaces@"), as the Round 1 plan says. The draft "My own inbox" opens now carries that Bcc itself.

## 13 Nov 2026: When we send, on Claim plan (migration 328)
Jonathan: "Also want to track the days I send outreach and times, to over time work out when is the best to send outreach or comms out". The tracking was already there (every "I sent it" keeps its day and time); what was missing was a way to read it. He said yes to a small table on Claim plan.
- A card under "By type and country", closed until tapped: first hellos (or follow-ups, a second chip) by day of the week and by time of day (morning 6 to noon, afternoon to 5, evening to 10, night), each with Sent, Opened, Claimed, Replied. Under it, the days he sent on and between which times, in his own time.
- Days and times are the space's own local time, not ours: an email sent in the morning in London is an evening one in Bali. The zone comes from the space's country and its place on the map (outreach_space_tz: one zone per country from tz_countries, the countries with several told apart by longitude, roughly).
- No winner before there is one: a day or a time of day needs 30 sends before it is compared (grey until then, and the card says "Too early to say"). With two or more over 30 it names the one with the most claims for each send, then claim pages opened, and says small gaps can still be chance.
- What counts: messages with a first-contact template (or the first thing we ever wrote to a space that had not written to us) are first hellos; "any questions?" after a claim page was opened and follow-ups are follow-ups; answers to their messages are left out. Since 1 October 2026, every channel together. Opened is a person (not us, not a machine) on the space's claim page within 30 days after the message; replied, within 45 days; claimed, any time after.
- Two things he was told: the time kept is when "I sent it" is pressed, so Spark's "send later" or pressing for a batch afterwards makes it wrong; and sending always at the same time leaves nothing to compare, so vary it once the daily numbers go up.
- At the time: 9 first hellos and 13 follow-ups, none of the 9 opened, claimed or replied to yet. Far too few to read.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 13 Nov 2026: a follow-up is held until a while after our last message
Jonathan: "Can we grey out the follow up so that by default follow-ups are not allowed until a certain amount of time after specific comms. Whatever time frame you think is best."
- The gaps, counted from the last thing we sent the space: a week after our first message; three days when they have opened their claim page since (his ruling of 14 Oct stands); two weeks after a second message or more of ours with no answer; a week after our answer to something they wrote. A follow-up date set on the space by hand ("Note and follow-up date", "Still talking: follow up in a week") is the day instead.
- Until that day, every button in Outreach that would write again is grey and says "Follow up from 20 Nov": on Waiting, on the To do lines for a sign of interest (with "Too soon to write again: held until ..." in the line), and the write button on the space's card. WhatsApp, Instagram and Facebook are held the same way.
- "By default": pressing a grey button opens "Too soon to follow up", which says when we wrote, the day and the rule, with "Leave it" and "Write anyway". Nothing is blocked for good.
- Not held: a first message, an answer to a space that wrote last ("They replied" is there for a reply that came in elsewhere), a space that has claimed, test lines, and the emails that name their own template (the Owner account one, the claim email from a signed-up line).
- Why a week: these spaces did not ask to be listed and the hello says "there is nothing you need to do", so a nudge inside a few days reads as chasing; a week is the usual gap for a first follow-up to a small business. Two weeks before a third message for the same reason, more so.
- The rule lives in the app (admin_outreach_screen.dart, _followFrom); the database is unchanged. Claim plan's steps are unchanged: "Opened their claim page" still lists a space at once, and its button in Outreach is grey until the day.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 14 Nov 2026: nomadmaps.io was "404 File not found"; a run that did not build the site no longer goes live
Jonathan, 08:59 his time, with a screenshot of GitHub Pages' "404 File not found" at nomadmaps.io: "Is this working?" (Claude had just answered yes from the database's side: calls were still arriving from pages already open.)
- What that page means: the address is set up, but the site that was put live has no index.html. Only build.yml puts the site live. The last run recorded was 717, the nightly one (event "schedule", 13 Nov 14:43 UTC, same code as 716 three hours before, which was fine), reported as passed.
- How a run can pass with no site: "Build web" sends Flutter's output through "tee", and without "pipefail" the step takes tee's result, so a failed build still counts as passed. The next step, scripts/export_map.py, then made app/build/web/data/ for the map file, and that folder went live as the whole site. The same is true of "Pub get" and "Run tests". Why Flutter failed in 717 is not known (GitHub's logs cannot be read from the session); a download timing out is the likeliest, as on 8 Nov.
- Now export_map.py looks first: app/build/web must hold index.html and the app's program (main.dart.js, .mjs or .wasm). If not, it prints the end of the build log, sends it to app_events (name ci_site_not_built, anon_id ci-build), takes the folder away and stops. With the folder gone the upload step fails, so nothing goes live, the site that was live stays, and the run is reported as failed in build_runs (and on the founders' phones).
- This upload is also what starts the build that puts the site back.
- Still to do by hand, since files under .github/ cannot go through the queue: "set -o pipefail" on the Pub get, Run tests and Build web steps of build.yml, so the step that failed is the one reported.
- The real cause, read from the first run with the check (718): Claude's own change of 13 Nov, the follow-up hold (bca83f5), did not compile. In the Waiting line it named a value "till" when the same function already had a "till" for the snooze. Run 716 failed to build, counted as passed, and put the empty folder live at 11:53 UTC on 13 Nov; Claude then told Jonathan "the build passed, it is live". The nightly run 717 did the same again. So the site was down from 13 Nov 11:53 UTC until the fix. The value is now "heldTill".
- So "passed" in build_runs did not mean the site was built, on any run before 718. From 718 on it does: a build that does not compile fails at the upload, and the compile error is in app_events (ci_site_not_built).
- Lesson for "is it working?": calls reaching the database say the database is up, not that the site loads. The site itself cannot be opened from the session; ask for a look, or use Chrome when it is connected.

## 14 Nov 2026: the survey's first question takes one answer; the other Outreach templates shortened
Jonathan, asked what was left open ("4 do this please"): the owner survey question on how people find the space, and the Outreach templates that still had the long wording.
- Owner survey, "How do most new people find your space today?" (owner_questions, key find_you): one answer now (multi false), and the hint says "Pick the main one." in place of "Pick any that apply." The question asks about "most" people, and all six answers so far had ticked two to six boxes, which says little about the main way in. Those six stay as they were given. Changed in the database; the app reads the setting from the question.
- Outreach templates, changed in the database with the old wording kept in outreach_templates_history: invite_listed_wa and invite_new_page_wa (one shared body, as their emails have), claim_looked, signed_up, reply_we_know_you, reply_we_know_you_premium, reply_already_listed, reply_several. They take the hello's own sentences of 12 Nov: "one of the founders of Nomadwise, where remote workers look for great places to work from", "we have a page listed for you, which you can check at", "If you would like to, you can look after and update your page, for free", "I'd be happy to answer any questions, just reply here", with the page link and the claim link each on a line of their own. Gone from all of them: "has a page on nomadwise.io", "Once it is yours, you can keep your opening hours and details up to date, and add your own photos and description, whenever it suits you", and "We have just added".
- claim_looked no longer carries the page link (the person opened the claim page from it); it asks whether they had questions, offers the claim, and says nothing changes if it was not them.
- claim_looked_wa: "good places" is "great places" (his ruling of 12 Nov); otherwise as it was, since it is the message that has brought claims.
- Left as they were: follow_up, followup_after_ours and its WhatsApp version (already short), reply_fee and reply_listing (answers to a question, the detail is the point), owner_account_how (instructions), forms_app_v3 (one group, already written to).
- Each changed template was previewed with a test space: every name and link filled in, and the designed email still turns the claim link into the button.

## 16 Nov 2026: Owner account, a price that does not say per what is asked on Save
Jonathan, on Ogre's new prices in Price check ("Dedicated desk" 150,000 TZS and "Meeting room" 50,000 TZS "does not say per day, week or month"): "When owner adds prices, is it possible depending on what it is, to prompt whether per day or per week or per month etc is needed".
- The "Per" box next to each price has been there since 9 Nov, with a gold edge when empty, but it could be left empty, so the question still came to us and went back to the owner by chat.
- Now, on Save in My listing > Prices, a window "One thing before we save" lists each price that needs it, with its amount and what is usual for that kind (meeting rooms per hour or per day, offices per month, a desk of your own per month, any desk per day, week or month), and the choices Per hour, Per day, Per week, Per month, Per year and "No set period". Save prices is live once each has an answer; Back returns to the list.
- Asked only where a period is expected: desks, offices and meeting rooms that have an amount. Not asked for the "Other" group (a locker, printing), for "price on request", or for a name that carries its own length ("10 day pass", "5 visits"). "No set period" is remembered for that visit only.
- Nothing is guessed for them: a name that says it ("Day pass") is still filled in as before; everything else is their choice.
- The step is recorded in Owner activity ("Was asked per what for a price").
- Ogre's two prices were saved before this; "Ask the owner to check" in Price check is the way to settle those.
- Not seen on a screen from the session (no local Flutter); the build is the compile check, and since 14 Nov a build that does not compile cannot go live.

## 16 Nov 2026: Price check, a pack of day passes is a pack, and a desk is a desk
Jonathan, on Avila Spaces Parque das Nacoes in Price check (four points, all about "100 Day Pass" or desks read as a meeting room): "I think this is correct, 10 day pass means 10 x day passes. So a bulk amount of passes".
- A pack of days in a name was only known up to 99, so "10 Day Pass", "20" and "50" were packs and "100 Day Pass" was read as one day at 1,950 euros: "the same thing as Day Pass", "unusual for a day", and dearer than a month. Any number from 2 up is a pack now.
- A pack is compared with the day pass beside it instead: a point is raised only when it costs more than buying that many day passes one at a time, or less than a single one.
- What a price is for (which space, how long) is read from its name first, then the group it is filed in, and the details last; "Per month" chosen by the owner comes before all of them. Before, the list of what is included counted as much as the name, so a flex desk with "4 hour meeting room per month" and a fixed desk with "8 hours meeting room per month" were both "a month at a meeting room", and one with an "address for head office" was an office.
- Two levels of one product ("Fixed Desk Basic Monthly", "Fixed Desk Premium Monthly"; "Private office for 2", "for 4") are not asked about as "the same thing": when the only words that differ are level words or numbers, they are left alone. Two differently named products for the same space and length ("Hot desk monthly", "Coworking membership monthly") are still asked about.
- Checked against Avila's ten prices and Ogre's in a copy of the rules: Avila now raises nothing; Ogre still raises "Dedicated desk" and "Meeting room" (no per what).

## 16 Nov 2026: Price check, the Correct box on a phone
Jonathan, with a screenshot of Correct "Flex Desk Corporate Monthly" on his phone: "Can this have better ui/ux on mobile for me. Month and year are too far away". The "Per" chips had wrapped (hour, day, week on one line; month and year on the next), the group chips took two lines as well, and the box used only about two thirds of the screen's width.
- "Per" and the group are each one bar of equal parts now, 44 high, every choice on one line: hour, day, week, month, year; Coworking, Meeting room, Private office, Other. The chosen part is dark; pressing the chosen "Per" again clears it, as before. A label too long for its part is drawn a little smaller, not cut. Each bar has a small caption above it ("Group", "Per").
- On a phone the box now takes nearly the whole width (12 at each side, was 40) with tighter padding and a smaller title, so the fields and bars have room and Cancel sits beside the save button. Corners are 8, per the house rule.
- The hint under "Shown on the page as" is no longer cut off.
- The same box is used for "Add a product".
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 16 Nov 2026: a space we put on Premium could not claim its page (migration 329)
Jonathan, with Aytek's reply from Ofis Voyvoda Istanbul to that morning's email: "Thank you for your listing. Unfortunately, the link you have sent does not work. Can you resend it."
- Found: for a space on Premium the claim page said "already on Premium" and, on a tap, "Someone has already claimed this listing"; and the claim itself was refused ("This listing is already on Premium"). Both took Premium to mean claimed. Six pages are on Premium because we put them there and have no owner: Ofis Voyvoda Istanbul, SOKKOOL, DEOS Coworking, Neighbors and Nomads, Nomio Coworking Lounge, Monday. Four of them were written to that morning with exactly that claim link.
- Now "already on Premium" needs an owner as well (claim_search and start_claim, changed in the database, live at once). The six open on their own space from the link like any other page; a free claim keeps their Premium.
- Not proven that this is what Aytek met: nothing was recorded of anyone reaching his claim page or his listing page that morning, and neither link could be opened from the session (the site cannot be reached from it, and Chrome was not connected). Both links are well formed in the email as sent, and his page is published in Webflow. Jonathan was asked to tap both in his own copy.
- This fault has been there since the "already on Premium" email was first written (migration 229): the email offered a claim the claim page refused. Nobody had followed the link from that email until now.
- 16 Nov, later: SOKKOOL opened its claim link at 10:02 UTC (a computer, not one of us), was on the claim page seven seconds and left without its space being picked for it, which is what the fault looked like. So at least one owner met it. Jonathan was given a short note to send them.

## 16 Nov 2026: "since you last looked" says its numbers in sentences (migration 330)
Jonathan, with the email Lisbon-Cowork got ("Shown in Google search 111", "Page views 15" in a table): "Your listing was shown in Google 111 times. 15 people viewed your listing page."
- Each line is a sentence now, the number in bold, in the same box: "Your listing was shown in Google 111 times", "Your listing page was viewed 15 times", "People asked for directions 3 times", "You received 2 requests". The line under the subject in the inbox says the same.
- The view line says "viewed 15 times", not "15 people viewed": a view is counted once per visit, so one person coming back another day is counted again. "Times" is always true. Jonathan was told and can have "people" if he prefers.
- When each line shows is unchanged (Google from 20; views, directions and requests above 0).
- Changed in the database (the model first, then the template), pushed to Postmark (200) and read back by the backup with the new words. No test email was sent.

## 16 Nov 2026: a space that knows us gets a hello without the introduction (migration 331)
Jonathan, with the hello to Gilis Rock Creative Studios open ("I am Jonathan, one of the founders of Nomadwise..."): "With the spaces already listed some will know we exist, others will not. I'd like to have different emails depending on if we think they know us or not. This one is an example where we have spoken with them in the past. If they know us I don't think we need to explain who we are, we can say along the lines that we wanted to let you know you can now manage and update your listing on Nomadwise, and then after reconfirm what their listing url is". He said yes to three things.
- The email. "Owner account: a space we know" is now "First contact: a space that knows us": a greeting, "you can now manage and update your listing on Nomadwise yourself, for free", the claim link, then "As a reminder, your listing is here" and the page. The Premium one is the same with the thank-you (badge, top positioning, use the badge in your marketing) in between. Subject "Your listing for {space} on Nomadwise". A WhatsApp, Instagram and Facebook version was added so the first hello there matches. The old wording is in outreach_templates_history.
- The switch. Each card can be told "They know us already" (More menu, and a KNOWS US chip once said). The email window has the same switch under Template whenever a first hello is open: one tap says it on the card and puts the other kind of hello in. Kept in space_contacts.knows_us (true, false, or empty for "not said").
- The guess, when nobody has said: a booking or partnership talk (as before). A card where they wrote to us once and nothing of theirs is waiting now gets this email too, instead of "thank you for getting in touch". A message of theirs still waiting for an answer is answered first, whatever the switch says.
- What the guess cannot do: 924 of the cards were made from our own pages and hold no history; what we know of those spaces is in our inboxes. Gilis Rock has no message on its card. So the switch does the work. Gilis Rock was set to "knows us". Offered to Jonathan: go through the inbox and mark every space he has corresponded with.
- "When we send" counts this email as a first hello.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 17 Nov 2026: a visitor's suggested tags go on in one tap; an owner is no longer sent to claim his own page (migration 332)
Jonathan, on the card "Neighbors and Nomads Coworking, Tags to add" in Quality > Suggestions: "What is this? What is the action, how can this become actioned". Then: "Yes please add all of that".
- What it was: 18 tags sent through "Add a tag" on the page, as a visitor, with no name. It was the owner himself (Steve), three minutes after his first sign-in: he pressed "I run Neighbors and Nomads" twice, was sent to the claim page each time ("Someone has already claimed this listing"), and went in as a visitor instead.
- The card had Open the page, Mark done and Dismiss. Nothing put the tags on: that was by hand, somewhere else.
- "Add these tags" on a "Tags to add" card. It shows first what would change (will be added, already on the page, not a tag the page can show), then on a yes puts the tags on the space, marks the suggestion done and writes what was done under it. The website run writes them to the page within about ten minutes (venues.tags_pending, emptied once written; the nightly read leaves a pending tag alone).
- The website run wrote tags only for a page with an owner's own content, and never the six tags of migration 218 (Swimming Pool, No Traffic Noise, Low Background Music, Instagramable, Vegan Friendly, Pass Required): their columns were not read. So an owner's tick for one of those six did not reach the page. A tick goes on now where the page's field is empty or says no; a field that already says yes keeps its own word.
- "I run this place" on a page that has an owner goes to the Owner account (nomadmaps.io/owner, which opens on My listing; from "Add a tag" the tags open ready to edit). The same for "Do you run it?" in "Something need updating?". A page with no owner goes to the claim page as before. Whether a page has an owner is read with listing_has_owner(slug); the page already says so itself.
- The form offers only what a page can show. Taken off: Day passes, Meeting rooms, Good coffee, Gluten-free options, Outdoor space (the page has no tag for them). Added: Quiet space and Swimming pool (on the page, missing from the form). Fast WiFi stays: the page shows a tested speed instead, and the card says so.
- Neighbors and Nomads: Comfortable seating, Low background music, No traffic noise and Instagrammable were added from his suggestion.
- Found on applying it: what a space holds is not always on its page. Neighbors and Nomads had aircon, office chairs, monitors, a call room, good for calls and 24 hour access recorded on the map, and its page showed none of them (only Pass Required, Enough Plug Sockets and Cozy). So the button sends every suggested tag to the website run, the ones already recorded too; the run writes only those the page does not show. The card and its note say "Already recorded, put on the page where missing". How many other pages lack tags their space holds has not been counted.
- Not seen on a screen from the session (no local Flutter); the build is the compile check. The website script was compiled and its tag writer run on sample data.

## 17 Nov 2026: "Owner changes to review" says what changed (migration 333)
Jonathan, with the phone notification for Neighbors and Nomads ("the owner submitted changes to their page. Read them in Owner changes and put them on, or send them back."): "when there is one saying owner has made changes, I'd like to know briefly what changes".
- The notification now reads, for that one: "Neighbors and Nomads Coworking: new description, WhatsApp. Review in Owner changes." An owner's submission is the whole listing, so what changed is worked out against what the space holds (owner_draft_changes): description (new, changed, removed), photos, tags added and removed (named up to three, counted above that), opening hours, the old pass prices, website, Instagram, WhatsApp, where requests go, the Premium message, and how many price-list changes are waiting. When nothing can be told apart, the old sentence is kept. It can never stop an owner's save.
- A long dash for a short one in the opening hours is not a change (Google writes "7:00 AM – 10:00 PM"; AT 06 would have read "opening hours" on every save).
- Found: Steve's changes were not in Owner changes. He submitted at 08:24 UTC, then edited something more at 08:35 and did not submit again; the page saves a draft three seconds after any edit, and that takes a submitted listing back to "draft", out of our queue, with nothing said to him or to us. His was put back in the queue by hand four hours later (nobody else was in that state). Offered to Jonathan: keep a submitted listing in the queue when the owner goes on editing, marked "edited since".

## 17 Nov 2026: a submitted listing stays submitted, and a watch on everything that waits on us (migration 334)
Jonathan, on keeping a submitted listing in the queue when the owner goes on editing: "Yes please do that. Is there a way to ensure that things don't get missed or dropped off. We wouldn't want it to affect / delay the owner experience".
- Stays submitted. The Owner account saves a draft three seconds after any edit, and that save took a submitted listing back to "draft": out of Owner changes, with nothing said to the owner or to us (Steve, Neighbors and Nomads, 08:24 then 08:35 UTC). Now a submitted listing stays in the queue with the later edits in it. The card in Owner changes says "Edited since submitting, 12 min ago", and for the first ten minutes "They may still be at it, so give it a few minutes".
- The watch ("Waiting on us"). Every half hour (at :03 and :33) every queue is read. Anything waiting longer than its limit goes to the phone in one notification, up to six lines ("Owner changes: Neighbors and Nomads Coworking (5 hours)"), and again once a day for as long as it still waits. Nothing is sent between 19:00 and 06:00 UTC (it is said in the morning), and nothing at all when nothing waits.
- What is watched and its limit: owner changes to review, an owner's price list to check, a claim to approve, an owner's message not read, a request to pass on (3 hours each); a website chat waiting for one of us (2 hours); a page not updated after a change, or a website run that failed on it (1 hour); a visitor's suggestion and a space's reply not answered (2 days each).
- Why a watch and not only the fix: the fix closes one hole. The first notification can be missed, a queue can be forgotten, a run can fail. The watch does not depend on knowing how something was dropped, only that it is still waiting.
- Not watched: an owner who saved changes and never pressed send (nothing is waiting on us there; a nudge to the owner was offered to Jonathan).
- waiting_on_us() lists what waits; waiting_on_us_run(true) says what would be sent without sending. Tried so: "Owner changes: Neighbors and Nomads Coworking (5 hours)".

## 17 Nov 2026: Price check, a pack is not questioned for being a pack
Jonathan, on Avila Spaces' "10 Day Pass": "I think for products that look like these 10 Day Passes these are fine to not question them, unless you suspect something else".
- A pack ("10 Day Pass", "20 passes", "5-day bundle") is never held against a month or a week. It is questioned only when it costs more than buying that many single day passes, or less than one day pass.
- The same now for a pack counted in hours, credits or sessions ("10 Hour Pass", "20 credits"): it is a pack, and since an hour or a credit is not a day it is held against nothing. "24 hour" is never a pack (24 hour access). A name that also says day, week, month or year keeps that ("Day Pass (8 hours)" is a day pass). A pack of hours is only read from a product's own name, not from its list of what is included.
- Not seen on a screen from the session (no local Flutter); the rule was run on sample names, and the build is the compile check.

## 18 Nov 2026: what an owner leaves unsent sends itself, unless it looks unfinished (migration 335)
Jonathan: "an owner can save changes but they have to press send? really?", then "i like the idea of auto save though. But, if you can somehow create a detection for something incompleted", and "ultimately its all about their experience, to make it as easy as possible".
- Before: what an owner typed was kept as a draft and came to us only on Save change. Left without that press, it sat there. Two losses nobody was told of: the price list was not kept at all (leaving the price editor lost it), and pressing Edit on another part undid the part being left.
- Now, fifteen quiet minutes after the last edit (a check every five minutes, owner_autosend_run), what was left unsent is looked at. Looks finished: it is sent for review, and the phone notification and the card in Owner changes say "Sent automatically". Looks unfinished: it is held, the Owner account says why with "Send as it is" and "Discard", and one email goes a day later if it is still there (kind changes_unsent, once per draft).
- Unfinished, and only in what was changed: a description emptied, under 40 characters, cut to less than half of a long one, or ending on a comma or a joining word; a day left "Not set" that had hours, or one that opens and closes at the same time; a price with no name, a price of zero, a new desk, office or room price that does not say per what, or the list emptied; a website, Instagram name, WhatsApp number or requests email that does not look right; a Premium message with a title and no text or the other way round.
- Not checked, on purpose: a name with no price (that is "Price on request"), closing before opening (spaces open past midnight), all photos removed (the editor cannot send that).
- What it cannot catch: a change that looks complete and that the owner decided against without pressing Cancel. It reaches us marked "Sent automatically". If the owner then undoes it, it is taken back out of our queue and the phone is told.
- The price list is kept as it is typed (owner_price_drafts) and comes back as it was left. Moving from one part to another keeps what was typed in the first; only Cancel and Discard undo.
- Discard sets the unsent draft aside (owner_drafts.discarded_at) instead of removing it: the owner sees the page as it is live, and what they dropped can still be read. Chosen because the database asks a person to confirm anything that removes rows and Jonathan could not see that prompt; it is also the better record.
- No "Save draft" button on Promotions and events any more: typing saves.
- Nothing goes on a page without one of us approving it, as before.
- Tried in the database on Ogre and undone again (nothing kept): a finished change was sent, then taken back when undone; a description ending "We also have a rooftop with" was held, shown to the owner with its reason, and the email written a day later, once; a finished price list was sent (6 changes) and an unfinished one held; Discard set the draft aside and the next edit started a new one. Thirty sample changes through the checks came out as meant.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 22 Nov 2026: the Enquiries tab lists which spaces have used free enquiries (migration 341)
Jonathan, after Madeira Friends Hub had its first free one (Lucas, a day pass for 22 Nov, sent to Luís the minute it came in): "does that mean then that madeira friends has now used 1 or its 2 requests?" and "how can I easily see this within nomadmaps?", then "yes please, build it".
- Before: the count was only in the phone notification ("Free enquiry 1 of 2 sent to ..."), in the owner's own account ("1 of 2 free requests left") and, once all were used and another came, under "Held for Premium". Nowhere listed the spaces part way there.
- Now: Control centre, Enquiries, a card "Free enquiries used (N)" under "Held for Premium". One line per space that is not on Premium and has used at least one: name and city, "1 of 2 used", when the last one came and from whom (first name), and how many are held. The fullest first, then the most recent. A space that has used them all is in red. The arrow opens the space. A look only: nothing there sends or changes anything.
- A free enquiry counts from the moment it is sent to the space (enquiries.free_slot), whatever comes of it. Enquiries from before the rule (migration 212) do not count. Spaces on Premium are left out, as the limit no longer applies to them.
- admin_enquiries_held() returns the list as 'free_used' beside 'held'; no new call from the app. The card says "enquiries", as the rest of that tab does.
- On 22 Nov the list held two spaces, each 1 of 2: Madeira Friends Hub (Funchal) and Sierra Cartel (Bengaluru).
- Not seen on a screen from the session (no local Flutter); the list was read from the database, and the build is the compile check.

## 22 Nov 2026: a space asks for its page to be removed (KoHub), and retiring a page already unpublished by hand
James Abbott, founder of KoHub (Koh Lanta), wrote to hello@ on 21 Nov: "Please remove this page; we do not agree to using our IP and listing bookings for our coworking and coliving space." Jonathan asked whether to comply or to apologise and explain; then, on retiring the page and marking the space never to be contacted: "go, do 1. and do 2."
- The routine for an owner who asks to be taken off: retire the page first, mark the Outreach line "They said no" with who asked and when, then one reply that apologises, says in two lines who we are (no bookings or payments, the button only passed a message on) and that we will not write again. By email on the thread they wrote on, not WhatsApp. No arguing the case while the page is up. Project doc: workflows/space-asks-to-be-removed.md.
- KoHub had never been written to and had had no requests; he found the page himself.
- What happened: retire asked for at 10:34 UTC (as the Retire button does). The ten-minute push run did not start by itself (the nudge trigger no longer wakes it for a retire request, and GitHub's schedule is slow), so Jonathan unpublished the item in Webflow by hand at 10:46 and added the redirect (/coworking/thailand-koh-lanta-kohub to /region/thailand-koh-lanta) himself. The run, started with nudge_github() at 10:51, then failed on that item with a Webflow 500: taking an already unpublished listing off the live site is not a 404 or 409 there. The item was archived and its slug freed through the Webflow connector, and the venue marked retired with a note.
- Fixed in scripts/webflow_sync.py: a listing with nothing published skips the "take off the live site" call and goes straight to archiving.
- Not fixed, offered to Jonathan: the nudge trigger does not start the push run on a retire request, so Retire can wait for GitHub's schedule (hours, not minutes).

## 22 Nov 2026: "Retire the page" starts the website run at once, for every page (migration 343)
Jonathan, after KoHub's retire sat with nothing happening until the run was started by hand: "3. a fix?", then "ok lets do that :)".
- Found: nudge_website_sync() woke the push run only for a venue that was queued or had been approved in the app. 949 of the 1,042 live pages came from Webflow and were never approved in the app, so for them pressing Retire only recorded the request; the run came with GitHub's schedule, hours later in practice. The card said "within a minute or two".
- Now a retire request passes that gate and the one-minute throttle, as an approval or Publish does. Nothing changes on a screen and nothing is sent to anyone.
- Tried in the database and undone again: a retire request on a live page that was never approved in the app queued the call to GitHub and moved the last-nudge time; before the change it did neither. No page was retired by the test.
- With the fix of the same morning (a listing already unpublished by hand is archived without the live call), a retire now runs through whether or not someone has touched the item in Webflow first.

## 22 Nov 2026: Prices overview, the day line under "Over time" says the share too
Jonathan, with a screenshot of the Views chart ("22 Nov: 3 of 21 views could see prices"): "can this part, include % as in % of page views could see prices".
- The line for the picked day now ends with the share, as the week by week list already does: "22 Nov: 3 of 21 views could see prices (14%)". Rounded to a whole per cent.
- A day with no views shows no share (nothing to take a share of).
- Only that one line changed (app/lib/screens/prices_overview_screen.dart). No database change, nothing else on the screen moved.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 22 Nov 2026: Prices overview, the most viewed pages can be highlighted and opened (migration 344)
Jonathan, on "Most viewed pages not showing prices yet": "i cant highlight these spaces, make this possible, and a link so I can easily click and open new tab, of space listing url".
- The names and the line under each can now be highlighted and copied (that card is a selection area).
- Each line has an "Open page" link under its views, in the site's red, which opens the space's page on nomadwise.io (nomadwise.io/coworking/<slug>) in a new tab. Hovering says where it goes.
- For the link, admin_prices_dashboard() now sends each waiting page's slug as well (one more field on each row of 'waiting', nothing else changed). All 367 live coworking pages have a slug, so every line gets the link.
- Tried in the database: the list came back with 15 pages, first SOKKOOL with slug indonesia-bali-sokkool-coliving-coworking.
- Only that one card changed. Not seen on a screen from the session (no local Flutter); the build is the compile check.
## 22 Nov 2026: area pages, "Meeting rooms in Shoreditch" and "Office space in Shoreditch"

Jonathan: "lets go ahead and build. build, get live, and i can review and we
can iterate". Built from the Design canvas "Office space area page" (copy by
Emily, agreed 22 Nov) and the doorway rules in the Nomadwise project
(growth-engine/2026-11-21-area-pages-doorway-rules.md).
- Webflow: one new collection "Area Pages" (6b02e00ec85f721ebc7a0090, URL
  /workspace/<slug>), template with the site's navbar and footer, breadcrumb,
  H1, intro, the list (rich text) and a side panel (rich text). Styles and the
  room-size filter are in the template's own custom code (head and footer).
  Items: /workspace/meeting-rooms-shoreditch-london and
  /workspace/office-space-shoreditch-london.
- scripts/webflow_area_pages.py writes every number from Nomad Maps (spaces on
  a live page in the area, their live products, each space's first photo).
  It runs inside the products step of the website push (called from
  webflow_products.py, so no workflow file changed), at most once an hour,
  and writes and publishes an item only when its text changed. Below 3 spaces
  a page is unpublished (doorway rule 7). Which pages exist:
  sync_settings 'area_pages'.
- Request: each Request button opens the space's own page with that price
  already chosen in the request pop-up (/coworking/<slug>?request=<price id>,
  prices.js fromLink). Requests arrive exactly as before.
- Meeting rooms intro: the cheapest room with at least 4, 10 and 12 seats.
  Fora prices are shown as "From £X an hour" with the line "Check VAT and any
  extras with the space when it replies" (VAT not stated on Fora's pages).
- Office space lists only spaces with a private office product (6), not every
  coworking space in the area as the mockup did.

Same day, after Jonathan's review:
- Request opens on the area page itself (Jonathan: "agreed"). prices.js now
  also runs on /workspace/ pages: a Request button opens the same request
  pop-up there, for that space and price. Sending goes through the space's
  own page, loaded out of sight in a hidden frame, so the request uses that
  page's form, listing name and import exactly as before. A space's page
  loaded that way shows no price list and is not counted as a page view.
  If anything fails, the button falls back to the space's page.
- Each card shows the opening hours ("Open Mon to Fri 8:30am to 6pm, closed
  at weekends"), the Google rating and a Directions link, and a numbered pin
  on a map of the area (Leaflet with CARTO/OpenStreetMap tiles, in the side
  panel; above the list on a phone). With a size picked, only those spaces'
  pins show.

## 22 Nov 2026: breadcrumb on country, region, location and listing pages

- The old breadcrumb was a row of dropdowns with no visible arrow: clicking
  "London" on the Shoreditch page opened a list of English cities instead of
  going to London, the links inside had no text, and listing pages left out
  the area.
- app/web/crumb.js (served at nomadmaps.io/crumb.js, loaded by the
  NomadwiseCrumb site script in Webflow on /country/, /region/, /locations/
  and /coworking/ pages) rebuilds it from those dropdowns: every step is a
  plain link up to its page; only the last step (the page you are on) opens
  a switcher, with a search box over 12 options. Flag at 20x15 on the
  country step. Listing pages get their area from venues.webflow_location_id
  -> webflow_locations (public read; only when the area page is in the
  sitemap) and end with the space's name. BreadcrumbList data is added.
- The old dropdowns stay in the page, hidden by a class the script adds
  after it has drawn the new trail, so if it fails they simply show.
- PostHog: breadcrumb_click, breadcrumb_switcher_open.
- Same day: the area pages (/workspace/) use it too. Their breadcrumb is
  generated text ("England / London / Shoreditch / Office space"), now with
  the country flag first (sync_settings 'area_pages' pages[].flag); crumb.js
  redraws it in the same style, without a switcher (the tabs switch).

## 23 Nov 2026: one name per country, the website's (migration 347)

- Spaces carried Google's country word, so counts split Czechia / Czech
  Republic, Cabo Verde / Cape Verde, United Kingdom / England. Jonathan:
  show the name most users understand, which is the website's Country name.
- A space whose word is the same country as its Region's Country (same ISO
  code) takes the site's name, now and from a trigger on every change.
- A word that is a different country from its Region is left alone and
  listed by country_name_conflicts() (admins): on 23 Nov a Bratislava cafe
  marked Czech Republic, and a space marked United States in a Thai Region.

## 23 Nov 2026: space counts on Countries and Regions (Coworking Global page)

- New Number field "Spaces" on Webflow's Countries and Regions. 
  scripts/webflow_counts.py (run from the website push after the area
  pages, at most hourly) sets it: live spaces per Region, and per Country
  the sum of its Regions by the Region's Country reference on the site.
  Writes and publishes only items whose number changed; drafts are
  updated, not published. Report: sync_settings 'webflow_counts'.
- The redesigned /coworking-global lists cities and countries from these
  numbers, so a country with no live spaces drops off by itself and each
  country appears once.

## 23 Nov 2026: Coworking Global page redesign (web/global.js)

- Jonathan chose design A: search first, then the most popular cities,
  then every country with spaces, then "List your space".
- The lists are Webflow collection lists (Regions and Countries with
  Spaces above 0, most first), so the page is complete without script.
- web/global.js, loaded from an embed in the new section, adds the
  totals line, quick city links, search over cities, countries and areas
  (areas: webflow_locations with at least one live space), Near me (the
  nearest city by its Latitude and Longitude), continent buttons and
  Show all buttons.
- PostHog events for the before/after comparison: cg_view, cg_search,
  cg_search_pick, cg_near_me, cg_city_click, cg_country_click,
  cg_quick_click, cg_continent_filter, cg_show_more, cg_list_space_click.
  The "before" baseline is plain pageviews and onward clicks to country,
  region, locations and coworking pages, which work for both versions.
- The old header and lists stay on the page, hidden, so going back is
  one switch in Webflow.

## 23 Nov 2026: messages through a Claude chat are logged in Outreach, and a space we are in touch with gets no sequence emails (migration 348)
Jonathan, when "Your first request for Madeira Friends Hub" went to Luís at 09:47 UTC, the morning after the two of them had settled that request on WhatsApp: "this email should not have been sent, because I messaged Luis through whatsapp yesterday and he responded. for future, any comms that comes through claude, should be updated within nomadmaps, so it stops any sequence emails".
- Why it went: the tip is sent one to seven days after a space's first request, and looked at nothing else. The WhatsApp exchange of 22 Nov had only been noted on the request itself (enquiries.handled_note), not on the space's Outreach line, so nothing knew of it.
- The rule for every chat: a message to or from a space that is written, drafted or reported in a Claude chat (email, WhatsApp, Instagram, Facebook, a call) is logged on the space's Outreach line as soon as Jonathan says it was sent or shows the reply. One call: `select public.log_space_message('<venue id>', 'out' or 'in', 'whatsapp' | 'email' | 'instagram' | 'facebook' | 'phone' | 'form', '<what was said>', '<when>');` It writes outreach_messages and moves last_in_at / last_out_at, as the buttons in Outreach do. Only the database owner may call it.
- In touch (space_in_touch): the space wrote to us, or a message of ours was logged through a Claude chat, in the last 14 days. Such a space gets no tips (first request, page complete, next thing, gone quiet) and no sign-in reminders. A reminder is held and goes when the 14 days are over; a first-request tip is let go, as its week will have passed.
- Not held, on purpose: emails the owner caused or needs (sign-in links, claim and change confirmations, a request passed on), and the monthly update.
- An Outreach hello of ours alone does not count as being in touch: only their answer, or a message logged from a chat, does. Otherwise every newly claimed space would lose its first reminders.
- Logged the same day, from the chats of 20 to 22 Nov: Madeira Friends Hub (WhatsApp out, in, out), NODE Bali (reply to Angel), KoHub (James's two emails and the reply between them).
- Checked: both Madeira Friends Hub and NODE Bali read as in touch, and neither is due a tip.

## 23 Nov 2026: price cards no longer say "Ask" on a group with no prices
Jonathan, looking at SwissOffices Astoria Kempinski's page (Private offices and Meeting rooms, both "Price on request"): "I don't like that it says "Ask"".
- Where a "From" price normally stands at the top right of a group, a group with no priced option said "Ask" in large type, above a line that already said "Price on request".
- First sent with nothing there on a computer and "On request" on a phone. Jonathan, asked what he would like in its place: "it should be friendly and professional, I think Price on request is fine". So it now reads "Price on request" in both places, the words the lines below already use, a little smaller than a price (15 px, not 19).
- The same in the Owner account's view of the page (My listing), which mirrors the live page.
- app/web/prices.js and owner_screen.dart. The sticky "from" line on phones already left such a group without a price.
- Not seen on a screen from the session; the page script was syntax-checked, and the build is the compile check for the app.

## 23 Nov 2026: a request by the hour cannot ask for a time that has passed, and a test request closed
Leonie sent a test request from the price list on Fora - Warnford Court at 13:57 on Monday 23 Nov, asking for Meeting Room 4 "from 10:00" that same day. Jonathan: "this was a request submission test we did. wanting to check that this makes sense", then "yes, please close this test request. and also stop the form accepting past times".
- What the test showed: recorded against the right space within the minute, the customer's "We have your request" email went a minute later, nothing went to Fora (unclaimed, no requests address), and it waited in Enquiries. All as designed. The form had accepted a start time four hours gone.
- The test request (9928b919) is closed through admin_enquiry_close as handled, with the note "Test request by Leonie, 23 Nov 2026. Closed at Jonathan's request. Never passed to Fora." No email went to anyone on closing.
- The pop-up (app/web/prices.js), for prices by the hour only (meeting rooms): when the day picked is today, "Starting at" lists only the hours still ahead (at 13:57 the list starts at 14:00), with a line under it, "Earlier times today have already passed." A time already picked that has gone moves to the next one. After the last time (20:00) today cannot be picked and the day moves to the next day the space is open. Pressing Send checks once more, for a pop-up left open: "That time has already passed, so we moved it on. Please check the day and time, then send again."
- Day passes, memberships and "I'm flexible on dates" are unchanged: a day pass for today is still a fair ask.
- It goes by the clock on the visitor's own device. The page does not know the space's time zone, so someone in another time zone asking for today can still be offered slightly wrong hours. Rare for a room wanted the same day.
- Not changed: the test still counts as one request in Prices overview ("Do prices bring requests?"), which counts every request on a coworking page. Offered to Jonathan to leave tests out.
- Tried with a set of clock times (13:57, 06:10, 19:30, 20:05, a closed Sunday, a pop-up left open overnight): each gave the right day and first time. Not seen on a screen from the session.

## 23 Nov 2026: test requests are marked and left out of the request counts (migration 350)
Jonathan, told that Leonie's test on Fora still counted as a request in Prices overview: "yes, leave test requests out of the count".
- enquiries has a new yes/no, is_test. A request is a test when it came from an @nomadwise.io address (those were already closed by themselves; now they are marked too), or when one of us closes it in Enquiries with More, "It was a test by us". That closes it, sends nothing to anyone, and marks it.
- Marked so far: three, all in the last 30 days: the two from a nomadwise.io address and Leonie's of 23 Nov from her own address.
- Prices overview (admin_prices_dashboard) counts requests without tests, in the rates, the daily bars and the week by week list. On 23 Nov the last 30 days read 4 requests on coworking pages where it had read 7.
- Nothing else that counts requests was changed (the Enquiries tab, the free requests used list, the Money line). Spam closed by hand is still counted as before.
- Tried in the database and undone again: closing a waiting request as a test gave status closed, is_test true and the note "A test by us, not a real request."
- A test from one of our personal addresses is not caught by itself: close it as a test by hand.
- Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 24 Nov 2026: Yellow Coworking Space was claimed by our own test, not by the space
Jonathan, on the space's card ("Claimed, never logged in", owner "Test Test", hello@nomadwise.io): "this looks like they claimed but never logged in. but this claim was a test by us."
- The owner was taken off with admin_remove_owner, as the card's own Remove owner does. The space is unclaimed again and its card reads "not reached": it has never been written to. Its page stays; the website push was asked for so the page no longer says it is managed by its owner. Nothing was sent to anyone, and no outreach goes out by itself.
- It was the only space still carrying one of our tests as its owner. The Outreach line for it was already marked as a test.
- Found while looking: 19 of the 46 claims on record are tests by us, and all 11 claims that picked the paid plan were ours. No real owner has picked the paid plan when claiming. Figures given to Jonathan on 20 Nov ("11 picked the paid plan, 8 dropped out before paying") were wrong for that reason; corrected in the project page listings/2026-11-20-pricing-philosophy-and-coworking.md.
- Not changed: nothing marks a test claim in listing_claims, and the Owners numbers still count them. Offered to Jonathan.

## 24 Nov 2026: a closed page's redirect always goes to its region page
Jonathan, retiring Xom Space (Ho Chi Minh City) with the card telling him to redirect its address to /coworking: "the new redirect should be the region page ideally", then "update this, for all instances where it simply results in /coworking".
- What was wrong: while a page is still coming down (the minute or so before the website run), the card works the destination out itself. It was never given the page's own region, so it guessed from the city's name, and "Thành phố Hồ Chí Minh" matches no region. It fell back to /coworking. Once the run had finished the card showed the right page (/region/vietnam-ho-chi-minh-city), but by then he had the Webflow window open with /coworking.
- Now the card is given the page's region (and location) and uses it. The order, the same in the card (website_screen.dart, _retireTo) and in the website run (scripts/webflow_sync.py, retire_target): the page's own region; then the region of its location; then, in the card only, a match on the name; then the country page (/country/...); only with nothing at all, /coworking.
- The website run also read the listing's region in one form only (a single reference). It now takes a list as well, and falls back to our own record of the region and to the location's region before giving up.
- Checked on 24 Nov: all 1,036 live pages have a region (1,035 directly, one through its location), so every page retired from now on gets a region page, including the 35 marked permanently closed that are still live. None of the 20 pages already retired was sent to /coworking by the run.
- /coworking is a real page (it shows the same as /coworking-global), so a redirect added to it by hand works; it is only less useful than the region page.
- The website run cannot add the redirect itself (Webflow answers 403: redirects by app are for Enterprise plans), so adding it stays a step by hand, with the two paths to copy on the card.
- Tried the run's rule on a set of cases (region as text, as a list, from our record, through a location, country only, nothing): each gave the right page. Not seen on a screen from the session.

## 24 Nov 2026: the Owner account names a place as nomadwise.io does, not as Google files it (migration 352)
Jonathan, on Working on Air's Owner account, where the line under the name read "Gili Air, Kabupaten Lombok Utara": "this is located on the island of Gili Air. within the location here, where it says Lombok, this I think is misleading, as I know the area. this should say 'Gili Air, Gili Islands' if anything. or just Gili Air".
- "Kabupaten Lombok Utara" is Google's city for the address: the regency Gili Air belongs to on paper. nomadwise.io files the space under its own region, Gili Islands, and location, Gili Air.
- Now the Owner account uses the site's own location and region names where the space has them, and Google's neighbourhood and city only where it does not. Working on Air reads "Gili Air, Gili Islands". Two equal parts are shown once.
- Where: the line under the name on My listing and in the page preview, the list of an owner's spaces, and the Location row in Settings (which keeps the country at the end). owner_screen.dart, _placeParts.
- owner_venues() and admin_owner_view() each send two more fields with a space, site_location and site_region. Nothing else they return changed.
- It is one screen for every owner, so other spaces change too, all in the same direction. Of the 28 claimed spaces on 24 Nov, eleven read differently: for example "Ubud, Bali" where it said "Ubud, Kabupaten Gianyar", "Thong Sala, Koh Phangan" where the second part was in Thai script, "Funchal, Madeira" where it said "Funchal, Funchal", "Stari Grad, Belgrade" where it said Beograd, "Exarcheia, Athens" where it said Athina, and Istanbul for the three SwissOffices.
- Not changed: the control centre's own cards and lists still show Google's words (offered to Jonathan), and nothing on nomadwise.io changed.
- Tried in the database as the owner and as one of us opening their account: both came back with Gili Air and Gili Islands. Not seen on a screen from the session.

## 24 Nov 2026: the Claim plan shows the share claimed, and how many claimed after we wrote (migration 353)
Jonathan, on Outreach, Plan, "By type and country": "would it make sense in these columns, to include in a % of % claimed, and claimed as a % of written to. cafes or coworking spaces might have different effectiveness. different countries might have different effectiveness".
- Under each Claimed number is its share of all the spaces in that row (coworking on 24 Nov: 23 of 362, 6.4%; cafes 6 of 641, 0.9%).
- A new column, "Claimed after we wrote": of every space we have written to, how many then claimed, with the share under it (coworking 8 of 60, 13%; cafes 0 of 14). On a screen under 780 wide it is a line under the row's numbers, not a column.
- Why it is not simply Claimed divided by Written to: "Written to" on this screen counts only spaces that have not claimed, and most claims came from spaces we never wrote to (21 of the 29 on 24 Nov). Dividing one by the other would have read 44% for coworking. The honest sum is: spaces written to that then claimed, over all spaces written to (the still unclaimed ones plus those).
- admin_claim_plan() sends wrote_first with each claimed page: true when a message from us went out before the space's first claim, to a contact of that space or to another contact with the same address (one company, several spaces). Messages after the claim do not count, and test contacts are left out. "Written to" itself still means what it did.
- A share is shown only from 20 up (20 spaces for the share claimed, 20 written to for the other); below that the count stands alone with "too few to tell", as Prices overview holds back a rate that one event would swing.
- What the share does not prove: many of our messages went to spaces that had already looked at the claim page or written to us, and three of the eight claimed within the hour. So it measures spaces we were already in touch with, not cold outreach.
- Not changed: the test claims are still inside Claimed (Instant Crunch Saldanha, a cafe in Portugal, is owned by Jonathan's own address and its Outreach line is marked as a test). Asked Jonathan.
- Tried in the database and undone before applying: 23 coworking claimed with 8 written to first, 6 cafes with none, the 974 unclaimed rows and 66 reached unchanged. Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 24 Nov 2026: Clean-up has a chart that should fall to zero, and Quality sends a weekly email (migration 354)
Jonathan, on Quality, Clean-up: "add a cleanup chart, so i can see visual, like bar chart overtime, similar to google search console indexing, where the goal is to have the bar chart line be zero. so i can see it reducing, and it increases if there's actions to take". Then: "send jonathan@nomadwise.io weekly email with overview on Quality area, which includes a chart and dashboard summary, in the simplest way possible".
- A new table, quality_daily, holds one row a day with what was waiting in Quality: closed places (temporary and permanent), live pages with no Location, suggestions, text upgrades and price changes waiting, and the count kept off the site. quality_snapshot() writes the day's row every night at 23:50 UTC (cron quality-snapshot). quality_counts() counts each exactly as its screen does; on 24 Nov it gave 21 and 29 closed, 32 with no Location, the same as the screens.
- The chart: above the Closed list and the No Location list in Clean-up, one bar a day, the last bar being the list as it stands this minute (it moves as soon as a page is retired). Beside the number: fewer, more or the same as a week ago. Tap a bar for that day. Not for the site has no chart: nothing there needs doing. On a phone the chart leaves with the rest of the top once the list is scrolled. cleanup_chart.dart, fed by admin_quality_history().
- The past: Closed is drawn back to 22 Sep 2026 (the first Google check), worked out from when each closure was first reported and when each page was retired. Those rows are marked estimated and the chart says so. It read 60 on 23 Sep, 72 at its highest in mid October and 50 on 24 Nov. A place Jonathan marks "Still open" leaves the count from that day. No Location has no past: it is counted from 24 Nov and fills in from there.
- Why the two are not stacked in one chart: No Location would have appeared on 24 Nov as a jump of 32 that never happened.
- The email: quality_weekly_send(), Mondays 07:31 UTC (cron quality-weekly), to jonathan@nomadwise.io only. The total waiting, a 28 day chart of closed places (bars made of table cells, so no picture has to be hosted), then five lines: closed places with the change on a week ago, no Location, suggestions, text upgrades and price changes waiting, and one button, Open Nomad Maps. Sent through Postmark as the other emails are, from spaces@nomadwise.io under the name Nomad Maps. Each one sent is noted in quality_emails. quality_weekly_send(p_dry => true) builds it without sending.
- The first one was sent to Jonathan on 24 Nov as a sample.
- Not seen on a screen from the session (no local Flutter, and the email was not opened in an inbox from here); the build is the compile check.

## 24 Nov 2026: a Performance number on My listing, "Short on time?", and what kind of owner each one is (migration 355)
Jonathan asked for an analyst on how owners use their account (Owen, see the project doc workflows/owen-owner-analyst.md). The first read, 8 to 24 Nov: 12 of 24 owners came in, 10 of them opened My listing, 2 opened Performance, nobody used "Looking for something?". Three changes were put to him and he said: "Yes. Build all".
- **A Performance number on My listing.** One line above the page: "Your page was in Google results 306 times in the last 30 days." with "See your performance", which opens the Performance tab. Google from 20; below that, page views from 10 ("People opened your page 14 times in the last 30 days."); below that nothing is shown, as the monthly email shows no small numbers. The numbers are the ones All locations already shows (owner_locations), now loaded for an owner with one space too. Not in a founder's preview. owner_screen.dart, _perfLine.
- **"Short on time?"** "Tell us what has changed and we will update your page for you.", with "Tell us what to change" and a Close. Shown on My listing and All locations to an owner who has never saved a change: at once if they have been in before, after 45 seconds on a first visit, and not once they start changing something. It opens the same window as "Looking for something?" with its own words; what they type is an owner_wishes row with trigger do_it_for_me, so it is answered in Owner activity like any other and they see "It's here now" when it is done. Closing it or using it puts it away for 30 days. It is the done-for-you service of 20 Nov, offered inside the account; its limits are unchanged and no limit is stated to the owner. ?help in the owner link shows it, to try. owner_screen.dart, _helpLine; owner_track answers help_offer and been_before.
- **Hands-on, Looker, Not yet in.** A tag beside each owner in Owner activity, and a count of each above the list. Hands-on: has saved a change (or changed the page before visits were recorded on 8 Nov). Looker: has been in, changed nothing. Not yet in: no visit on record. It looks at everything recorded, not the period picked. On 24 Nov: 14, 5 and 5. The five lookers: Coworking Space H24, Stone Soup, SwissOffices, The Hustle Deck, Workspace 6.
- **A request from an owner joins "Waiting on us"** after 3 hours. Until now nothing told us when one came in.
- New steps recorded, so the next read can say whether these work: perf_shown and perf_open, help_shown and help_dismissed.
- No email was added or changed (his decision of 12 Nov stands).
- The count of 24 owners includes Jonathan's own test claim (Instant Crunch Saldanha).
- Tried in the database and undone: owner_track as an owner who has saved changes (no offer), as lookers (offer), as an owner who has never been in (offer, not been before), and after closing it (no offer). Not seen on a screen from the session (no local Flutter); the build is the compile check.

## 24 Nov 2026: our own test claim is not counted as claimed in the Claim plan (migration 356)
Jonathan, asked whether Instant Crunch Saldanha (a cafe in Portugal owned by his own address, its Outreach line marked as a test) should be left out of the Claimed numbers, and on how the new shares are shown: "ok fine, lay any stats out how you think is best".
- admin_claim_plan() sends "test" with each claimed page: true when the space has Outreach lines and every one of them is marked as a test. On 24 Nov that is one page, Instant Crunch Saldanha.
- In the Claim plan such a page still counts as a space, but not as claimed: cafes read 5 claimed where they read 6 (0.8% of 641), Portugal 2 where it read 3, and the top line 28 where it read 29. A muted line under "How far we are" says how many are left out and why.
- A claim is only treated as a test when its Outreach line is marked as one. To leave another out, mark its line as a test in Outreach.
- Not changed: the Owners numbers and the claims list still count test claims (the wider offer of 24 Nov stands), and the page itself and its owner are untouched.
- Tried in the database: 23 coworking claimed with none a test, 6 cafes with one. Not seen on a screen from the session.

## 24 Nov 2026: a phone notice opens the screen it is about (migration 356)
Jonathan: "What would be good is if there's a way how I can then click into that notification and it takes me to the owner account for that change to approve, because sometimes I then need to go to Nomad Maps, find it."
- Tapping "Owner changes to review" opens the control centre on Owner changes with that space's card first. If the change is no longer waiting, a line says so.
- Also linked: Update suggested (Owner changes), Owner price list to check (Price check), a claim to approve (Owners), Enquiry to pass on or held (Enquiries), Waiting on us (Home). Chat notices already opened the chats. Every other notice is as it was.
- How: notify_click(title, message) works the link out from the notice's own words, and notify_phone adds it, so none of the functions that send notices changed. The control centre reads &show (paid, enquiries or owner) and &space; both survive signing in. Link shape: nomadmaps.io/?admin=centre&show=owner&space=<id>.
- Tried in the database: each kind of notice gave the right link and an ordinary one gave none. No notice was sent to try it (it would ring the phones). Not seen on a screen from the session; the build is the compile check.

## 24 Nov 2026: a request passed on by hand counts as a free request (migration 357)

Giulia's request for TLoft Coworking Space (Bangkok, unclaimed) was passed on to info@tloftbkk.com from the Mary chat. Jonathan: "this should count as 1 free request", then, asked whether that is the rule from now on, "Yes, from now on".

- Before: only a request that went out by itself to a claimed space was counted (`enquiries.free_slot`). One a founder passed on to an unclaimed space was never counted.
- Now: "Pass on" by email and "Passed on WhatsApp" count the request, while the space is under the limit (2) and not on Premium (`enquiry_pass_counts_free`). Above the limit a founder can still pass one on; it is not counted, so the count never reads "3 of 2".
- The 8 requests passed on before today stay uncounted (his choice). TLoft's was counted by hand: 1 of 2.
- Not changed: the email to an unclaimed space still does not mention the free count. A space that later claims its page finds its count already started.
- Checked in a rolled-back test: a second passed-on request for TLoft counts (2 of 2), a third does not.

## 24 Nov 2026: "Pick a Region" opens the help with Ask Claude, on the Blocked card too
Jonathan, with Living On Air Kertasari waiting in Blocked for a Region: "we do have an ask claude for locations, but not for regions".
- There was one (migration 189: the nearest Regions with their distance, a first verdict, Ask Claude, and the full list one tap away), but it opened only from the REGION box on a New spaces card or a Queued space. The Blocked card, where a space with no Region waits, had only "Pick a Region", which went straight to the plain list. It had been asked twice in all, last on 20 Oct.
- Now "Pick a Region" on the Blocked card and "Change region" on a Queued space both open that help. Nothing is lost: "See the full list" there is the old picker, and a new Region can be asked for from it as before.
- Tried for real on Living On Air Kertasari (Labuan Kertasari, Taliwang, West Sumbawa): the first verdict read "The nearest Region, Lombok, is 50.5 km away, so this probably needs a new Region", and Ask Claude answered with one option, a new Region named Sumbawa, high confidence. That question is the third row in region_asks, asked from the session, not by Jonathan.
- Not changed: the Region of the space itself. Jonathan picks it.
- Not seen on a screen from the session; the build is the compile check.

## 24 Nov 2026: opening hours and prices an owner saves go on the page by themselves (migration 358)
Jonathan, on the Owner flow step "Auto-approve safe fields. Wifi, hours and prices go live at once; only text and photos wait for you": he had asked what "Add to Monday" meant, and when told the idea would wait for a decision with Leonie: "i dont need to get approval for each individual thing in coworking, she's given me autonomy to go ahead with what i think is best". Asked "Shall I build auto-approve for those three now?": "yes".
- Wi-Fi was there already: a test done at the space goes straight on the page (migration 262). This adds the other two.
- Opening hours: when the owner presses Save change and every day reads like hours ("9:00 AM - 5:00 PM", "Closed", "Open 24 hours"), they are put on the page at once. If a day that had hours is left empty, a day opens and closes at the same time, or a day holds other words, they wait as before.
- Prices, the old day, week, month and cappuccino boxes: put on at once when each reads like a price ("250,000 IDR", "2.50"). Anything else waits.
- Prices, the price list: each change is approved as a Go in Prices would approve it when it is ordinary. A removed price always. A changed number when it is within ten times the old one (the same stop the daily price check uses). A new price, or new wording on an old one, when its name and lines are short and hold no link, email address or phone number, and nothing looks unfinished (no name, zero, no "per day"). The rest wait in Prices.
- What still waits for one of us, always: the description, photos, tags, website and Instagram, WhatsApp, where requests go, the Premium message. If a save holds both kinds, the hours and prices go on and the rest stays in Owner changes, where the card now shows only what is left.
- Only what the owner pressed Save change on. Changes left unsent, which are sent for them after 15 minutes, wait for one of us as before: the owner never said "save".
- The owner is told what happened. All on: "Saved to the page. Your opening hours show on nomadwise.io within about 10 minutes." Part on: "Sent. Your opening hours go on the page now, within about 10 minutes. The rest waits for us to read, usually within a day or two: description changed." No "Waiting for Nomadwise approval" label on a part that is on its way; the Prices part says "Saved. Your new prices show on your page within about 10 minutes" until they are there. When nothing is left to read, the usual "Your changes are on the page" email goes, as after a founder's approval.
- We are told each time: a phone notice "Went on the page by itself" with the space and what it was, and what is still to read. "Owner changes to review" now comes only when something is left.
- A new price saved twice inside the ten minutes before the page is written is not sent twice: the same one is left alone, a changed one is checked again and takes the place of the one on its way.
- Off switch: sync_settings 'owner_auto_live' {"on": false}. It was switched on once the screens were live.
- The Owner flow step is no longer "Build it": it reads "Hours and prices go on by themselves" under Runs itself, and the ask Leonie added for Monday's page is marked done.
- Tried in the database as an owner and undone each time: unreadable hours waited; a new description with good hours put the hours on and kept the description waiting; a cappuccino price alone went on and the draft was closed; "€1,2,,2,,2" waited; of two new prices, "Day pass" went on and "Offer at www.spam.com" waited; a price list sent for the owner waited; with the switch off nothing went on. Not seen on a screen from the session.

## 24 Nov 2026: the hours and prices switch is on, and our test claims are left out of the last two Owners counts (migration 359)
- The build with the new screens passed (run 808), so sync_settings 'owner_auto_live' was set to on at 14:44 UTC. From then an owner's saved hours and prices go on the page by themselves (migration 358).
- Jonathan, asked whether to leave our own test claims out of the Owners numbers as in the Claim plan: "yes". On checking, most Owners numbers already did: the Owner flow and Home's claims leave out a claim whose email is in owner_flow_team_emails or holds "nomadwise", or whose owner name holds "test". That rule catches all 20 test claims of the 50 on record. What had been said on 24 Nov ("the Owners numbers still count them") was too broad.
- Two counts had no rule: "claimed after we wrote, last 30 days" in the Owner flow signals, and "paid" in Analytics. Neither was wrong on the day (5 and 5; the three paid claims, all ours, are from September and outside the period), but each would have counted the next test. Both now use the same rule, kept in one place: claim_is_test(email, name).
- Not changed: the Owners list itself still shows Instant Crunch Saldanha, because its owner on record really is Jonathan's own address; and the card "Claims approved by themselves" lists every such claim (three, all real).

## 24 Nov 2026: what a customer is sent about their request is copied to spaces@ (migration 360)
Jonathan: "yes i think request confirmations to customers should be copied to spaces@".
- Before: the email to a space about a request was copied to spaces@, the emails to the customer were not. "We have your request", "we passed it on" and "we could not reach the space" went to the customer alone, so nobody on the team saw what the customer had been told.
- Now each of those carries a blind copy to spaces@nomadwise.io (every kind ending _nomad in send_enquiry_mail). Blind, so the customer sees one sender and no second address. A reply from the customer goes where it went before.
- Not changed: emails to a space, their wording, who they come from. Nothing is copied when the email already goes to spaces@.
- Tried in a rolled-back test: the "passed on" email to a customer carried the blind copy; the email to a space was unchanged. No real email was sent to try it.
- Separate, not done here: the forms on nomadwise.io (Webflow) send their notices to hello@. Jonathan wants those at spaces@ too. That address is a Webflow site setting (Site settings, Forms) and cannot be changed through the Webflow tools the session has.

## 25 Nov 2026: Claude is asked about the Location of every page in Ready to approve by itself (migration 362)
Jonathan, on the Ready to approve cards: "I am not initially trusting the use Nimman [suggestion] ... I'm always clicking on nearby spaces on a map and then clicking on Ask Claude, and then tend to be approving those and relying on those ... it's making it take a little bit longer than it should do".
- Why Claude: of the 50 times he chose after asking Claude, he took Claude's first option 49 times. The yellow "Suggested Location" box is worked out from distance to the nearest listed places only.
- Now, every two minutes (cron `location-ask-auto`, `location_ask_auto(8)`), the database collects answers that have come back and asks Claude about up to eight more pages in Ready to approve that have a Region, no Location chosen by him, and no question yet (or one that failed over a day ago). Same question as the Ask Claude button, with his earlier choices and reasons. An automatic question has no asked_by.
- On the card, Claude's answer replaces the yellow box: "Claude: Nimman · high confidence", its reason, "Use Nimman" (or "Create X" for a new Location, "Use the Region page only" when nothing fits), the other options as "Or X", and the map as before. When the nearby places agree, a line says so. When the page already has the same Location, it reads "Claude agrees". Until the answer is in: "Asking Claude about the Location".
- Taking an option from the card is recorded like a choice after Ask Claude, so later questions keep learning.
- Daily question limit 50 to 150 (about one cent each, at most about 1.50 dollars a day). Off switch: sync_settings 'location_ask_auto' {"on": false}.
- Tried live: two questions asked by the job (Spaces Theobalds Road: Holborn, high; Silver Building: Canary Wharf, high) and answered within 40 seconds.

## 25 Nov 2026: Claude reads each space's own website before approval (migration 363)

Jonathan: "is there a way to not have to look at their website, if you can do this for me. I'm ideally wanting to move to you being able to learn from me and also then move through these space listings with minimal error". Every space in Ready to approve gets a check (Claude with web search and web fetch, up to three searches and two pages): list it / look yourself / not coworking / closed, what it is, what a laptop worker can buy, prices from its own site, the website. Shown as a box on the card, with "Not for the site" when the check says no and "Claude got this wrong" for his correction. His decisions (approve, not for the site with reason, sent back) are recorded by a trigger on venues in listing_judgements, with what the check had said; each new check is given his corrections and the decisions that went against the check. Runs every two minutes, three at a time, at most 120 a day, about 10 to 25 cents a check. Off switch: sync_settings listing_check_auto. Sent by the code-change route because the Supabase approval box did not open in Claude for Jonathan ("its not opening within claude, sorry, need another solution, all good").

Migration 363, first five checks (25 Nov 2026, run by hand before switching on): The Fyve list (day pass EUR 18.45), Veloa.Space list (day pass GBP 20), Life Space check (prices only in an image), Arboretum check (members' club: is the day pass open to anyone?), Outsite Lisbon check (Google says number 111, its site 109). About 30,000 to 68,000 tokens in, 1 or 2 searches and pages each, roughly 10 to 22 cents a check. Switched on afterwards. Build 815 passed but GitHub Pages returned a server error on deploy; this note goes out to deploy again.

## 26 Nov 2026: an owner who sent a change counts as Hands-on (migration 364)
Owen's read of 24 to 26 Nov. Stone Soup, a Looker, came back on 24 Nov, was shown "Short on time?" and six minutes later sent a change to their page, but the visit holds no edit_save step, only "submitted", so they stayed tagged Looker and would have been offered "Short on time?" again. The tag in Owner activity and the offer now both count a "submitted" step as a saved change. Database only. Why that visit recorded no edit steps is not yet known.

## 26 Nov 2026: the cappuccino price is one box
Owen's read: Sun Society, a new cafe owner in Bangkok, opened "Cappuccino price" twice on 26 Nov (27 seconds, then 3 seconds) and left it empty both times, while saving their description and tags in the same visit. Jonathan: "go on this".
- What the part asked: a Currency box first (a list you can type into, already on the space's own currency), then the amount. A price typed into the first box finds no currency and goes nowhere.
- Now: the amount box comes first and is ready to type in, with the currency sign in it as before. Under it: "In Thai Baht (THB). Change currency". The list opens only when that is pressed (step coffee_currency, so we see how often it is needed).
- Not changed: the words above the box, how it is saved, and the price list of a coworking space.
- What is not known: why they left. It rests on one owner. Their description mentions a co-working space, and as a cafe their account has no price list, so they may have been looking for somewhere to put those prices. That is Jonathan's call (the 6 Nov decision: a price list is for coworking spaces).
- App only, no migration. Not seen on a screen from the session; the build is the compile check.

## 27 Nov 2026: "Want to also send your request to these spaces?" (Jonathan)

A visitor sent by ChatGPT asked myOffice (Dubai Marina) for desks for a team of 3 to 5 from Monday, went on to a nearby space's page and had to start again; the second request arrived as one person with no date. Jonathan: after a request is sent, offer to send it to other spaces, with enough about each to choose (and where it is).

Built in `app/web/prices.js`, on the "Request sent" screen of the price list request:
- Up to three spaces from the page's own "Also in <area>" list (`page_nearby`), each with photo, name, Google rating, distance from the space just asked, lowest price, and a "View" link that opens in a new tab.
- Nothing is ticked to start with. The button counts the ticks ("Send to 2 spaces"). A space only gets a request from a visitor who chose it by name.
- Each one goes through that space's own page loaded out of sight (as area pages do), so it is filed, passed on and held exactly like any request. The words say what is wanted in general terms ("A day pass"), with the same people, day and message. The space is not told the visitor asked anyone else.
- A page on Nomadwise Premium offers none (`page_nearby` returns nothing there, the 26 Nov rule). Not on cafe pages or area pages. Spaces already asked in the same visit are left out.
- A send is never tried twice: one that fails says "Not sent. Open their page to ask them."
- Counted in PostHog: `also_offer_shown`, `also_tick`, `also_send_pressed`, `also_request_sent` (with `to` and `ok`), `also_view`.
- Also new: `site_enquiry_sent`, for a request sent from the site's own pop-up (the "What do you need" box on a page with no matching price), which had no "sent" step before.

Not built yet: the small map with numbered pins (needs each nearby space's position from `page_nearby`), and the same offer after a request sent from the site's own pop-up.

### Later on 27 Nov: the Request sent screen, spacing and landscape (Jonathan)
Jonathan on the first pictures: the green circle looked cut off, check padding and spacing throughout; on a computer the height was too much, lay it out landscape, the other spaces side by side.
- Computer: "Request sent" and the reply line sit in one row beside the tick; what was asked is one strip (What, People, When); the spaces are cards side by side with the photo on top and the tick box on the photo; "No thanks" and the red button sit at the bottom right. About 650px tall with three spaces. One space alone keeps the row layout.
- Phone: more room above the tick, even gaps between the blocks. Once the extra requests have gone, the What/People/When table steps aside and the screen returns to the top, so "Sent" beside each space is in view without scrolling.
- Jonathan, 27 Nov: "use the red option". The Done button on the Request sent screen is red (it was teal), on every listing; with nothing ticked it reads "Done". The teal left in the request form itself (the chosen people button, the typing outline) is unchanged.
- A look-only link: `/coworking/<slug>?show=sent` opens the Request sent screen on the real page with sample details and the spaces nearby. Nothing is sent or counted; the button only acts it out, and a line says so. Closing it leaves the request form empty as usual.
- Jonathan, 27 Nov: "do 1". The same offer now follows a request sent from the site's own pop-up (a page with no prices, or the older Send a request button). When that pop-up shows its thank-you, the Request sent screen opens over it with the spaces nearby; what the visitor wrote, their name and email go to each space they tick, word for word. Only when there is a space to offer; otherwise the site's own thank-you is left alone. Counted as `also_offer_shown` with `from: site`. Also fixed: `site_enquiry_sent` was being counted for requests from the price list too (since 09:13 that morning); it now counts only the site's own pop-up.
- Jonathan on the live preview, 27 Nov: (1) the green tick replayed its drawing each time a space was ticked, "weird"; (2) what happens with more than two or three spaces, maybe a sideways scroll or an arrow; (3) the cards want a slightly stronger border. Now: the tick draws once and stays still; ticking a space changes only its tick box and the button, nothing else is redrawn. Up to four spaces are offered (all that `page_nearby` gives): on a computer four sit in a row that scrolls sideways, three in view with the fourth peeking and a round arrow at whichever end has more; on a phone they stay stacked. Card and list borders are a shade darker (16% black, was 8%).
- Jonathan, 27 Nov: "View" took the visitor away from sending to several spaces; how can they get enough to decide whether to tick the box. "go for both":
  1. Richer cards: Google rating with the number of reviews; area name with the distance ("Dubai Marina · 610 m from myOffice"); the price for what was just asked (a day pass request shows that space's day pass; a space with prices but none for this says "Day pass: price on request"); its first two features as small tags.
  2. "More details" replaces "View" and opens inside the pop-up: photos to flick through (arrows on a computer), address with a small map and "Open in Google Maps", the week of opening hours, the price list as on the space's own page, all its features, and "Add to my request" (ticks the box and returns to the cards) beside "Back". A quiet "Open their full page in a new tab" stays at the bottom.
  No new data: photos, features, hours, area and map are read from the space's own page (already fetched for the card photo), address and prices from `page_prices`. Every piece is optional, so a page without one simply leaves it out. Counted: `also_details`; `also_tick` carries `from: details` when added there.
  Checked on a stand-in page only: the reading of real pages (photos, features, hours) uses the same class names the live page script already relies on, but had not been seen on a real page when this was written.
- Later on 27 Nov, Jonathan on the live details view: it made the pop-up taller, "maybe just the info they need to know or want to know, within the card". So the second screen is gone from the cards (no "More details", no "View"; its code is kept but nothing opens it). Each card now carries everything: a photo that can be flicked through (small arrows on a computer), name, Google rating and number of reviews, area and distance, opening hours in one line ("Open Mon to Fri, 9 AM - 6 PM"), the price for what was asked, two features. The pop-up keeps one size.
- Jonathan, 27 Nov: "show 2.5 spaces instead of 3.5, so images are slightly wider and more space". With three or four spaces the row on a computer now shows two and a half cards and scrolls sideways with the arrows; photos are wider and a little taller (124px), and the lines of text fit on one line each. Two spaces still share the width.
- Jonathan, 27 Nov: "does it not still feel a little tall". When there are spaces to offer, the Request sent screen keeps its top short: the green tick, "Request sent" and who replies sit in the top bar itself (the bar no longer repeats the chosen price and photo), and what was asked is one line ("Your request: Day Pass · 3 to 5 people · Monday, 30 November 2026") in place of the three-box strip. About 560px tall on a computer (it was about 670). With no spaces to offer the screen is as it was.
- Jonathan, 27 Nov: feature tags ("aircon" and the like) keep the site's 8px corners, never fully rounded pills; and the card photos a little taller (146px on a computer, was 124).
- Jonathan, 27 Nov, on the request form: the teal fill on the chosen "How many people" button was too heavy; "white with red outline, I think, but clear that it's been selected". The chosen button is now white with a red outline and red bold words. The rest of the teal in the request form and price list went with it, so red is the only accent (the 26 Nov look): typing outline and focus rings are dark, the newsletter tick is red, "terms", "Visit website" and "Show all" are dark medium-weight links with no underline that turn red on hover.
- Jonathan, 27 Nov, on the live form: "unsure if this is too bold". The chosen button keeps its red outline and red words, but the words are no longer bold (same weight as the others), so it reads as chosen without shouting and the button no longer changes width.
- Jonathan, 27 Nov: "still looks too thick". The chosen button's red outline is now the same thickness as the grey outline on the others (1.5px, it was doubled); red outline and red words are what mark it.

## 27 Nov 2026: listing headings do not repeat the city; new Locations and Regions show as Creating

- Jonathan, on Splendorflex: "shouldn't say Nijmegen twice". `h1_label` in `scripts/webflow_sync.py`: when the area's name already carries the city ("Nijmegen Centrum", "City of London", "Kuta (Bali)"), the heading is "<name> in <area>" with no " - <city>" after it. A place after "|" or ";" at the end of a name is dropped too ("Café Deins und Meins | Neu-Ulm" in Neu-Ulm). Six live headings made by the sync were fixed by hand the same day and their items published: Splendorflex, The Work Project One Leadenhall, Halkin 68 King William Street, The Wren Coffee, NODE Bali, Café Deins und Meins. Older headings written in the "<name> in <city> - <area>" order were left as they are.
- Jonathan: "can we do loading on new locations and regions". A queued space waiting for a Location or Region asked for from the app is no longer counted under Blocked: it shows under Queued as CREATING with a progress bar, and the list reads itself again every 20 seconds for up to 8 minutes. The run creates and links it in a minute or two (CBD and Southbank for Melbourne, 27 Nov: requested 16:01 and 16:03, created and linked 16:03:59).

## 28 Nov 2026: the nearby map on each Ready to approve card

Jonathan: "I'm opening up the choose from map, to assess whether it looks like it's in the correct area, as well as assessing it compared with the others that have been assigned. Maybe the map on this screen?" Each card in Ready to approve now shows a small map (190 px) under the Location lines: the space as the dark dot, the listed places around it coloured by their Location, and a key of the Location names with counts. It does not drag or zoom, so the page scrolls past it; a tap (or Open map) opens the full map as before. Built only while the card is on screen; each one counts one Dynamic Maps load (790 used in November to the 28th, 10,000 free a month). The answer for each space is kept while the app is open.

## 28 Nov 2026: the listings goal, 10,000 live (migration 367)

Jonathan: "Can you create a tracker that shows bar chart daily" (new pages live, in Nomad Maps), then "Similar like this [the Home charts]. Want to track progress. I want a goal of getting 10k listings live so want to gamify to get this done". `admin_listings_goal()`: pages live (website_status released, as Home's "spaces live"), the goal and daily target from sync_settings `listings_goal` ({"goal": 10000, "daily": 25}; 25 a day reaches 10,000 in about a year), new pages each London day for 30 days (`new_page_live_at`, migration 178), the streak of days in a row with at least one, the best day, the last 14 days' pace. Home: a "Listings live · goal 10,000" card first under Where we stand (progress bar, next milestone, today of 25, days in a row, last 7 days, best day, 30 daily bars with the target as a dashed line, green on days that reach it, the finish date at 25 a day and at the current pace). Ready to approve: a strip with the goal bar and today's bar. Note: Webflow's 20,000 CMS items allow about 2,000 to 2,500 more spaces as pages are built today (growth-engine/2026-11-25-webflow-capacity.md), so 10,000 needs a leaner build, Enterprise, or serving pages from Nomad Maps.

## 28 Nov 2026: what 10,000 could mean, on the goal card (migration 368)

Jonathan: "also want to somehow paint a picture on why 10,000 is good. That it will mean a probability of average daily requests of a certain average value, that it would mean an average mrr of x based on xyz metrics". The Home goal card has a "What 10,000 could mean" box: requests a day and a month, claimed spaces, Premium a month and fees on bookings a month, today against at the goal, and a total a month. Requests scale per coworking page (all requests come to coworking pages; the new pages are coworking), claims at today's rate. The money lines rest on guesses kept in sync_settings `listings_goal` (premium_share 10%, premium_eur_month 7, office_share 15%, office_close 1 in 15, office_fee_eur 3,300, desk_book 7%, desk_fee_eur 30), shown in words under the box; changing them needs no new app. At 28 Nov: about 5.6 requests a day and about EUR 6,000 a month at 10,000, most of it from office fees, which is the least tested guess.

## 28 Nov 2026: a checklist on each Ready to approve card, and Approve all green (migration 369)

Jonathan: "I want to minimise the risk that a space is allocated to the wrong location, or a new location is created that is the incorrect name, or a space doesn't have enough photos, or a space has duplicates of photos within the selected 5", then "If you're confident that approve all green works, then go ahead".

- Four lines on every card, green, amber or red: Website (green only when the website check says list it and the address on the site is this place), Location (green when chosen by Jonathan, or when the page's Location is Claude's first answer at high confidence and the nearby listed places or Google's area names say the same), Photos (green at five or more with no two the same photo), Name (amber for words Google added after ; or |, over 50 letters, or all capitals).
- Approve now needs five photos (was three).
- Photos: `admin_ready_photo_checks()` compares the chosen photos' image embeddings (photo_embeddings, from photo_suggest.py); cosine 0.95 or more, or the same link twice, is "the same photo". On 28 Nov, 5 of 142 waiting pages had such a pair. photo_suggest.py now never picks two such photos and avoids 0.92 or more while other good photos remain; PROMPT_VERSION 3 rescores the waiting pages, keeping every photo found before and asking Google for nothing new; hand-picked photos are never replaced.
- New Location page: warnings before creating (a Location in the city with a close name, the city repeated, a number, a street word, a name Google does not use for the spot, with Google's names shown); Create asks "Create anyway?" when there is any.
- "Approve all green" above the cards: approves every all-green page after one confirmation that lists them, writing exactly what Approve writes (approved, publish asked for, slug and Region locked, photos made his). The page is still built and checked before it goes live; one that fails the check waits under In Webflow.

## 28 Nov 2026: "What if" grid for Premium on the Home goal card

Jonathan asked why 10,000 listings only gives about EUR 200 of Premium a month. It is claim rate x share paying x price, all three small today (2.8% claimed, 10% paying as a guess, about EUR 7 a month). He said yes to a "what if" on the card. Under the table in "What 10,000 could mean": Premium a month at the goal for today's claim rate, 5%, 10% and 20% (rows) against today's price, EUR 15, 30 and 50 a month (columns), with today's cell marked and the share paying kept at the model's guess. Read only, no taps; nothing in the model changes.

## 28 Nov 2026: fees by ticket size on the goal card (migration 370)

Jonathan: "how the % of booking request plays out, with small products, medium and higher ticket" and "Looking to refine how mrr could look per 10,000 spaces". The fee line on "What 10,000 could mean" is now worked out per ticket size, with a table under the Premium grid: small (hour, day pass, meeting room: 60% of requests, 12% book, fee EUR 5), medium (monthly desk, team for a few weeks: 30%, 7%, EUR 100), high (private office, team of four for a year: 10%, 1 in 15, EUR 3,300). The split comes from sorting the 13 real people behind the 18 requests in the last 120 days; booking rates and fees are guesses, kept in sync_settings 'listings_goal' -> 'tiers'. At 28 Nov this gives about EUR 3,900 a month in fees at 10,000 (was EUR 5,600 with the single 15% office rate); almost all of it is the high tier.

## 28 Nov 2026: goal card tables fit a phone

Jonathan's screenshot showed numbers breaking over two lines on mobile ("€10,00 / 0", "1 in / 15", "€3,30 / 0", "Request / s"). Both tables on "What 10,000 could mean" now give number columns their own width (they never wrap) and let the label column take the rest; the Premium grid shows EUR 10,000 and up as "EUR 10k"; the fee table's "Requests" heading is now "Share".

## 28 Nov 2026: the money model moves off Home

Jonathan: "I'd not like this modelling showing on the main dashboard screen, but somewhere else accessible. I'm wanting dashboard to have the running numbers as is." The "What 10,000 could mean" box (headline, table, Premium grid, fees by ticket size, worked-out-from note) now opens on its own screen from a "What 10,000 could mean" link under the new-pages chart on Home. Home keeps the running numbers: progress bar, pace and finish date, today, streak, last 7 days, best day and the chart.

## 28 Nov 2026: cafes on the "What 10,000 could mean" screen (migration 371)

Jonathan asked how cafes could make money, saw a mockup, and said "Okay go on cafes". The model screen (not Home) now ends with "What cafés could add": café pages live, café views by month as bars, and three ideas with today (EUR 0) and a month: stay and eSIM links on café pages (views x EUR 0.01, a tenth of an eSIM article), featured cafés (one EUR 10 a month spot per city with 10+ cafés), café Premium (claimed cafés x 10% x EUR 4). About EUR 190 a month at 28 Nov traffic; almost all of it is featured spots. The app cannot read PostHog, so views live in sync_settings 'listings_goal' -> 'cafes' -> 'months', written by a weekly scheduled task that reads PostHog (project 99075) for the live café pages. The rates are guesses in the same place.

## 30 Nov 2026: copy and Google buttons on every Pages card
Jonathan: "i want to be able to copy the name of the space so i can google it". Each card header in Pages now has a copy button (puts the name on the clipboard) and a search button (opens Google with the name and place typed in). Shared header, so it shows on every tab.

## 30 Nov 2026: one photo is enough to approve; the page handles fewer than five
Jonathan: "it should be possible for me to list this space with less than 5 photos. some spaces dont happen to have that many. bubt the listing page just needs to still look ok". Approve now needs one photo (app and sync, MIN_PHOTOS = 1). Five still fill the page, and Approve all green still needs five, so short pages are always looked at by hand. On the live page, Webflow only shows its photo grid when the fifth photo is set; with fewer it showed a narrow slider with an empty space beside it (already the case for the four live pages with three or four photos). prices.js now draws a grid in its place on computers (one large and two beside it, two side by side, or one across), and the phone grid does the same for one or two photos.

## 30 Nov 2026: chats no longer sit on a spinner; lighter reloads while photos are found
Jonathan: "why is this taking so long to load" (the Splendorflex chat). Between 14:41 and 14:53 UTC the database was cancelling queries for taking too long; the chat's reading never came back, so it span. A chat reading now gives up after 15 seconds with "This is taking longer than usual. Trying again…", and tries again eight seconds later. The Pages screen's 20-second reload while photos are being found now reads only the lists (not Next up, Claude's Location picks or the website and photo checks), and skips while the page is out of sight; Next up alone took about 3.7 seconds a reading and was the database's biggest cost.

## 30 Nov 2026: Sitemap first in the Pages row
Jonathan: "in the filter options, Sitemap is always cut off the list, but this is actually the one I most like to see". The Sitemap chip now comes first, before Candidates.

## 1 Dec 2026: Claude model moved to claude-sonnet-5-5
claude-sonnet-4-5 was retired by Anthropic on 30 Nov 2026, so every Claude call made from the database (Ask Claude for Locations and Regions, the website check, price reading, the site chat on nomadwise.io, admin reads) answered 404. The Vault secret anthropic_model was set to claude-sonnet-5-5, which every one of those functions reads first; that fixed them at once. Migration 372 changes the name written in each function as a fallback too. Only two asks had failed (Industrious Brickell's Location, Cubo Soho's website check); both were asked again.

## 1 Dec 2026: Claude answers without thinking first
Jonathan, Ask Claude on YourOffice Denver: "says your answer could not be read." claude-sonnet-5-5 thinks before answering unless told not to, and the thinking used up the whole answer length, so no answer was written. Every Claude request from the database now sends "thinking": {"type": "between_tools"}, this model's way of turning it off (migration 373; applied by hand first so it took effect at once, and safe to run again). Two Location asks that had failed this way (YourOffice Denver, Industrious Brickell) were asked again and answered.

## 1 Dec 2026: clicks no longer reach the maps under dialogs
Jonathan, a screenshot of Google's "Keyboard shortcuts" box over the Approve dialog: "why is this appearing". On the web a Google map is a page element of its own, so a click on a dialog drawn over a card's map could land on Google's own links at the foot of the map. The small map on each card now has a PointerInterceptor over it all the time (it only ever opens the full map), and the city page map gets one while a dialog or menu is open over the page.

## 1 Dec 2026: Ready to approve cards lead with "Where it goes"
Jonathan: "all im doing is looking to see whether a location has been assigned, but this location part is too small. can you make this whole area easier to visualise, better UI, simpler, but still giving me confidence that all things have been worked through". Each card now opens with a bordered "Where it goes" panel: Country and Region small, the Location in large type (tap to change), a green or amber line saying whether it is settled and why (the same test as the checklist), Claude's suggestion when there is one, the page address, and the nearby map beside it on a computer (under it on a phone). The border is green when the Location check passes. Under it the four checks start with one line: "All four checks pass. Ready to go live." or how many to look at. A website check that passed is folded into its line (tap to open); one that did not stays open.

## 1 Dec 2026: a new Location's name on the site and label can be written
Jonathan: "it should be possible to update the label and name on the site, in addition to the slug being editable". The New Location page has two more fields, Name on the site and Label, filled with the usual pattern ("Area, City" and "Cafes & Coworking Spaces in Area, City") and following the area name until written over, with a button back to the usual. Only a written-over value is sent (taxonomy_requests.site_name and .label, migration 374); the sync uses it in place of the pattern.

## 1 Dec 2026: Home charts show a box on hover, and the new pages chart opens a day
Jonathan: "can these charts be clickable. with hover over with split". Every bar on Home now shows a box on hover (a long press on a phone): the day or month in full, the total, what it is made of with shares (new pages: coworking and cafes; page views: older pages and new since Sep), against the target where there is one, and the change on the bar before for the monthly charts. A bar of "New pages live each day" opens the pages that went live that day, coworking then cafes, each opening its space (admin_pages_live_on, migration 376). Outreach and owner activity bars still open their own lists, now with "Tap to ..." in the box.

## 2 Dec 2026: founders can fill in the photos of a page whose owner added their own
Jonathan, on Lady Dinah's Cat Emporium: "this cafe owner, uploaded 2 photos, where it overwrote the previous 5 photos I added for them ... I want to be able to edit and add 3 more, by doing copy image address". Page upgrades left owner-photo pages alone. Now Photo gaps lists them too (counted by the owner's photos, with "Its owner added N photos; saving here changes their list too."), and saving there writes the owner's own list (owner_content.photos and website_photos) and asks for the page to be written again, as an owner's own save does (admin_owner_photos_set, migration 381). The owner sees the same list in their Owner account.

## 3 Dec 2026: no empty opening hours on a phone; owners asked for hours at once
Jonathan, on Ellipsis (Chiang Mai, Google has no hours for it): the phone page showed day names with nothing beside them, and "If there is a situation where there are no opening [hours], this is one of the most important things, so we should build into the flow to ask the owner straight away". prices.js hides a week with no hours on a phone (the computer layout already did). Migration 383: opening hours first in the owner's next thing to add (page_parts), and a message from the team in the owner's chat when a page goes live with an owner, or an owner arrives on a live page, and the page has no hours (owner_hours_ask trigger, once per space, switch sync_settings 'owner_hours_ask', off until Jonathan approves the wording).

## 3 Dec 2026: Pages short of photos, filtered by count and ranked by views
Jonathan: "within quality, i should easily be able to see a full list of spaces, and filter on how many have only 1 photo, ranked by average monthly page views, and then to be able to open up that listing in google, and to also have the ability to [paste] google urls for missing ones, and also easily reorder". Quality > Photos > Add photos now has filters (All, 1, 2, 3, 4 photos, each with its count), ranks pages by their average views a month (our own counter, page_counts, over the last 12 months or since the page's first view), shows that number on each card, and has Open on Google on the card. Show more goes to 2,000. Pasting image addresses and reordering stay on the photo page (Add photos). Migration 384: photo_gap_rows(), admin_upgrades_photo_gaps(p_q, p_limit, p_photos), admin_upgrades_photo_gap_counts(). On 3 Dec: 574 pages short, 361 of them with one photo.

## 4 Dec 2026: ask temporarily closed spaces if they are opening again
Jonathan: "For these temp closed spaces I'd like to be able to send an email or WhatsApp message to them if we have those details, to ask them if or when they will be opening up again." A temporarily closed card in Clean-up > Closed has "Ask if reopening". It offers the ways we hold (email, WhatsApp, Instagram) with an editable message: the email goes from Jonathan through the outreach sender (answers to spaces@, unsubscribe line, daily cap and 30-day rule, with "Send anyway"); WhatsApp opens with the message written and Instagram copies it and opens their page, each recorded with "I sent it" (outreach history, kind reopen_ask, without moving the contact's outreach step). The card then says when and how they were asked (venues.closed_asked_at, closed_asked_via). Migration 385. On 4 Dec, of 22 temporarily closed: email for 5, WhatsApp for 3, Instagram for 18, nothing for 4.

## 5 Dec 2026: founders add a cappuccino price from a space's screen

Jonathan, in Gecko Coffeehouse: "With this [space] I want to be able to add cappuccino price". Founders now see "Cappuccino: ..." under the nomadwise.io line on a space's screen in the app, with Add price / Change. The price is saved as typed, with its currency (venues.coffee_price), and the website push writes it to the page's Cappuccino Price field within minutes, or once a queued space has its page; an empty save takes it off. A price the owner set in their Owner account stays theirs and is shown, not changed. Migration 386; scripts/webflow_sync.py send_coffee_prices.

## 5 Dec 2026: big cappuccino prices written short
Jonathan: "But idr for example would be 35k instead of 35000". A price saved in the app is tidied as the pages already write it: 10,000 or more becomes thousands with a k (35000 IDR, 35.000 IDR, IDR 35,000 all save as 35k IDR; 32500 as 32.5k), and a three-letter currency in front moves behind the number. Smaller prices stay as typed (€3.50, 1300 Ft). Migration 387: coffee_price_tidy().

## 6 Dec 2026: pass on an enquiry by a Facebook or Instagram message
Jonathan sent Naplab Chula's enquiry on Facebook by hand (the space has no email), then: "Yes do it" to a way to record that. The pass-on window has "Send it by Facebook or Instagram" under the phone box. It opens a window like WhatsApp's: pick Facebook or Instagram, the message is copied (and their Facebook or Instagram opened when we have the link), he sends it there and presses "I sent it". The enquiry leaves the list as passed on (passed_to Facebook Messenger or Instagram), the message is kept on the space's Outreach contact when it has one, and the customer gets the "passed on" email, which says Facebook or Instagram instead of WhatsApp. Migration 388: admin_enquiry_message_draft, admin_enquiry_passed_message.

## 6 Dec 2026: cappuccino price in the "Review a space" form
Jonathan, adding Starbucks Coffee in Victoria: "When adding this space I still couldn't add the cappuccino price, which was £4.45". The review form has an optional "Cappuccino price" field under Neighbourhood. It travels in the review (payload coffee_price) and goes on the space once the review is verified, tidied like a founder's save and written to the page by the push; an owner's own price is left alone. Migration 389: trigger trg_apply_review_coffee_price on submissions. Starbucks Coffee (Victoria) was given £4.45 by hand.

## 6 Dec 2026: Cappuccino prices list in Quality
Jonathan: "I'm wanting to work on increasing the number of cafes listed with their prices. So might be wanting to review spaces we don't yet have prices for, looking at menus on Google to obtain prices". Quality has a "Cappuccino prices" entry and list: live cafe pages with no price anywhere (page, app or owner), most viewed first, city chips with the most missing, a search, and on each card a price box with Save, Open on Google (for the menu photos) and See the page. A price from another cafe in the same city shows as the example, for the currency and how it is written. Saving uses admin_set_coffee_price, so the price goes on the page within minutes. Migration 390: coffee_gap_rows, admin_coffee_gaps, admin_coffee_gap_counts. On 6 Dec: 317 of 654 cafe pages without a price (Bangkok 39, London 38, Chiang Mai 27, Lisbon 27).

## 6 Dec 2026: Cappuccino prices search filters as you type and finds any space
Jonathan, typing "geck" for Gecko Coffeehouse: "this search bar isn't showing spaces listed, i should be able to easily filter". The search now filters as you type and looks through every space on the map (cafes and coworking, with a page or not), those without a price first. Each card says the price it has now ("Cappuccino now: ...", the owner's shown but not changed here), "No page yet" where there is none, and the button reads Change when there is a price. The city buttons still show only the cafes there without a price. Migration 391: admin_coffee_gaps(p_q, p_limit, p_region).

## 7 Dec 2026: a page with five photos keeps five
Jonathan: "a space once they have 5 images, can replace or update, but they should maintain at least 5 images. so they can add more, and then select the best 5 they want". In the Owner account, when the page shows five photos, a photo can be replaced but not removed unless a sixth has been added first. Owners can hold up to ten photos while editing; the first five go on the page and the others are marked "Not on your page", so they drag their best five to the front. The preview shows the first five. Backstop in owner_save_draft: at most five photos are saved, and a change sent with one to four photos is refused when the page shows five. Migration 394.

## 9 Dec 2026: visitors test the WiFi on a listing page (migration 396)

Jonathan: Google reviews hardly ever give a WiFi speed (17 places searched, one mention, five years old) and a space's own website inflates it, so he wants genuine speeds collected from people working there. It also turned out the new listing page showed no WiFi speed at all, even where we have one (AT 06 72 Mbps, NODE Bali 242 from app tests that never reached the page). Chosen, option B of the mock-ups: the speed joins the hours line under the heading ("WiFi 72 Mbps"), and a WiFi box sits above "What's here": the speed with "Tested at <space> by <first name>, <month>" and a "Test it yourself" button, or "No WiFi speed yet. Working at <space>? Test it in 15 seconds and it goes on this page." with a red "Test the WiFi" button. A speed with no test date reads "Been here lately? Check it's still right."

The test runs in the page: the browser's location first (to check the visitor is at the space), then four downloads at once of nomadmaps.io/speedtest.bin for 10 seconds after a 1.5 second warm-up, stopping after 40 MB. page_wifi_test applies the owner test's checks (mobile data, no location, location worse than 300 m, no pin, more than 250 m away). A test at the space goes on the page at once with the first name given (letters only, first word, 20 characters) and the month; Jonathan chose automatic when the location checks out, and first name plus month. Only the distance is kept, not the location, as the window says. Limits: 6 tests an hour per connection (a hash of its address), 30 a day per space.

The page reads the speed from page_wifi, so a new test shows at once. Tests from the Nomad Maps app and an owner's test count as tested too (shown with the month, no name: app users never agreed to their name on the website); the existing ones were backfilled. The website push writes tested speeds to Average Internet Speed (wifi_speeds_to_send / wifi_speed_sent, 20 a run) and the nightly pull leaves them alone. PostHog: wifi_test_open, wifi_test_result {verdict, mbps}. Files: supabase/migration396_visitor_wifi_test.sql, app/web/prices.js (v2Wifi), scripts/webflow_sync.py (send_wifi_speeds).

## 9 Dec 2026: no obscene names with a WiFi test, and Remove name (migration 397)

Jonathan: "what about if they use an obscene name". The first name a visitor gives with a WiFi test is now checked against a list of obscene and offensive words in English, German, Spanish, French, Italian, Portuguese and Polish/Russian slang, also when hidden inside a longer name, written with repeated letters, or spread over several words ("F u c k"). A match still counts the test and shows the speed, with no name; the visitor is not told, so there is nothing to work around. What was typed is kept for us (visitor_wifi_tests.typed_name). Short words that are also parts of real names only count when they are the whole name, and some are left out altogether, checked against Nigel, Nazia, Nigar, Dickson, Cassandra, Shital, Kunta, Fukuda, Kike, Ho, Assunta, Titus, Analisa and Thai names such as Pornchai and Pornthip. Quality > WiFi tests in the app lists visitors' tests (space, speed, time, whether it was at the space, the name and whether it is on the page), with Remove name, which takes the name off the page and keeps the speed (admin_wifi_tests, admin_wifi_test_counts, admin_wifi_remove_name).

## 9 Dec 2026: cafes get their own website check (migration 399)
Jonathan: "for cafes we just need to make sure they do not say no laptops allowed". The check from 363 asked cafes the coworking question, so 6 of 8 cafes came back "not coworking". A cafe is now asked only whether it says laptops are not welcome (verdicts list, check, no_laptops, closed), needs no website of its own, and is given only cafe lessons. Coworking checks are unchanged. The card says "Laptop check" for cafes. The 8 cafes already checked were asked again.
## 9 Dec 2026: Pages screen rides out a busy database
"Could not load the control centre" (code 57014) is the database not answering in time. A first load now tries twice more before saying so, in plain words ("The database is busy right now ... Nothing is wrong with your spaces"). A reload that fails while lists are on screen keeps them. The 20-second reload for spaces waiting on a new Location now runs once per space, not forever: three spaces whose Location requests had failed on 1 Dec (Webflow CMS item limit) kept it running for over a week. Those three requests were filed again and the Locations created.

## 10 Dec 2026: Find photos on a card with none
Jonathan, on Speira Cafe: "would have been better if there was a way where you could run the suggested photos". The photo run of 8 Dec 23:32 found no photos for the Crete cafes although Google has them (Google calls failed), and saved that as "none found", so the cards stayed empty and he added photos by hand. Now a run that hits a Google error for a space tries again next time instead, and a queued card with no photos and none found has a Find photos button that runs the search again (the best five go on the card by themselves). Six spaces left empty that way were reset to be searched again.

## 10 Dec 2026: name suggestion for spaces named after a street address (migration 400)
Jonathan: "if i dont know about the name ... how can i change it and make sure the slug isn't shit", then "can this be considered for next time". A queued card whose name is a brand plus a street address ("WeWork Cra 11B #99-25") shows a suggestion in Where it goes: brand plus the area ("WeWork Chicó Norte"), or brand plus the street ("WeWork Carrera 12A") when that brand already has a space in the area or no area is picked yet, with the page address it would get. Use this sets the name and the slug; Edit name opens the edit form; Keep as it is sets venues.website_name_ok so it does not come back. Street words are spelled out (Cra Carrera, Cl Calle, Ac Avenida Calle, Jl Jalan and so on), and only a name with a house number after the street counts, so "Cafe Calle 8" is left alone.

## 11 Dec 2026: owner descriptions keep their bold, sub-headings and number ranges
NODE Bali's description (first Premium owner) reached the page with "### Desk Setup" and "**Work in peace**" shown as typed, "2–10 people" turned into "2, 10 people", and a heading and line repeated. rich() in webflow_sync.py now turns "### " into a bold line and **words** into bold, and leaves out a paragraph or heading that only repeats the one before it. no_dashes() turns a dash between two numbers into "to". The owner's words are otherwise untouched.

## 11 Dec 2026: NODE Bali's first evening on Premium
- Owner-change card: "Requests go to" is compared with the address in use (it showed as a change every time), and a submission with nothing changed says so (migration 402).
- "Your changes are on the page" email: one per space in 3 hours; later approvals in that time go on quietly. Jonathan: "to be emailed after each individual change, is a bit much" (migration 403). A change sent back always emails.

## 12 Dec 2026: the site menu no longer covers the photo viewer's X
Jonathan: "theres no X button after a user clicks on the photo". The Webflow menu (.navbar-2) has the highest layer number there is (2147483647) on screens 1280 to 1439 wide and 1920 or more wide, above the photo viewer (2147483000), so it sat over the viewer's top bar with the space name, the count and the X. Other widths were fine, which is why it was missed. While the viewer or the WiFi test is open (html.nwv2-lock), or the request window is open (.nwp-sheet.open), the menu now drops behind. Checks of full-screen layers should include 1366 and 1920 wide.

## 12 Dec 2026: health check no longer calls a cancelled run a failure
Jonathan: "why is it saying that stripe plans failed today". The hourly Stripe run of 11 Dec 20:53 UTC never started: it was waiting behind a website push (they share the queue "enrich") and GitHub dropped it when three more pushes joined the queue at 20:55. Its result was "cancelled", which the health check showed in red as "Failed". Nothing was wrong with Stripe: every website push runs the Stripe step at its end. The health check now reads the last five runs of each job and shows the latest one that was not cancelled; if all five were cancelled it says "Did not run ... another job was in the way. Nothing failed" in grey.

## 12 Dec 2026: no pass lines under the description when the page has a prices box
Jonathan, on NODE Bali: "i cant figure out where this day pass week pass month pass is written in the descritpion, so i can remove it, because the prices are already set". The lines are not in the description: the sync writes the owner's simple prices (owner_content.prices day, week, month) as lines after it. A page with live products (venue_products) shows the same passes in its prices box, so on those pages the lines are now left out and any written before are removed. Only NODE Bali and Place Coworking Phuket had both. Pages without a prices box keep the lines, and the cappuccino price is unchanged.

## 12 Dec 2026: Owner account photos match the page; Performance chart card fixed
- Jonathan: "within the owner account, the display of the photos, is now different to the actual display on live". The Owner account (and the founder's team edit) drew five photos (one large, four small); since the photo viewer of 10 Dec the page shows three. The preview now does the same: one large photo with two stacked beside it on a computer, three near-square in a row on a phone, a "Show all N photos" (phone: "N photos") label when there are more, and a tall photo cut from the top (_CoverPhoto).
- Jonathan: "within performance, the by day container, looks broken". The chart card sits beside "What people searched for" in a row of equal height (IntrinsicHeight). The chart used a LayoutBuilder, which cannot report its height, so the row took the searches card's height and the bars ran out of the bottom of the card, hiding the page-view bars and the dates. The chart now has a fixed height.

## 12 Dec 2026: suggested photos for live pages short of photos (migration 404)
Jonathan: "is it possible to iterate through existing listings that dont have enough, starting with those that have only 1 photo or have less than 4 photos and have the highest number of views". He chose the top 100 (about 600 Google photo look-ups, roughly $4 once; December's 1,000 free ones were already used) and to check the photos before they go on.
- photo_suggest.py takes up to 3 live pages per run from live_photo_todo(): fewer than four photos, not an owner's page, at least five views a month, most viewed first. It finds and scores photos exactly as for a queued space (pick_five, shared) and keeps the shortlist on the venue (live_photo_suggestions). The function returns nothing once 100 pages have had suggestions, so the Google cost stops there.
- Pages short of photos shows the five large, laid out as the page shows them (Jonathan: "i want to view them in a good size"; mock-up approved): tap for full size, Remove one, "Use these N" (through admin_upgrade_photos), "Change or reorder first" (the photo editor, the page's current photo in any free slot) or "Not these". Used or dismissed suggestions are not offered again. Nothing goes on a page without one of those presses.

## 12 Dec 2026: reorder the suggested photos on the large view
Jonathan: "i should be able to reorder with the initial images, that are shown bigger, because i cant really see the photos properly when smaller". On a card's suggested photos (migration 404) a photo can be dragged onto another place, or moved with the arrows, and photos 2 to 5 have "Make photo 1". "Use these" saves them in that order. The photo editor is still there for pasting new ones.

## 12 Dec 2026: the photo editor shows the photos large
Jonathan, on the photo editor (thumbnails beside long links): "this isn't the ideal view for me, i cant really see the images, and then its difficult for me to make a decision". Mock-up approved ("yes go"). The editor (_PhotosPage: new listings, Pages short of photos, Edit photos on owners' pages) is now up to 1,000 wide and shows the five slots as the page does: photo 1 large and marked "Main photo", 2 and 3 beside it, 4 and 5 below. Tap for full size; drag a photo onto another place, or the arrows and "Make photo 1"; Remove on each. A free slot takes a pasted image address or an upload. The links list is still there behind "Show the photo links".

## 13 Dec 2026: one food or drink photo at most among the suggested five
Jonathan, on a suggested set with an iced coffee and a frappe as photos 4 and 5: "there should be less photos of food/drink. probably limited to only 1". The suggester (pick_five, used for new listings and live pages alike) now counts a photo as food or drink when CLIP puts 12% or more of its belief on the food and drink sentences, or its best match is a food sentence or one of the food-led positives (coffee on a table with the room behind, a pastry counter). At most one such photo is picked; fewer than five are suggested rather than a second drink. PROMPT_VERSION 4, so queued spaces not yet approved are rescored (free: their photo links are already known). Live pages with suggestions not yet used or dismissed are cleared so they are picked again under the new rule, also free.

## 14 Dec 2026: a free claim sent twice is one claim (migration 406)
Herb Library's free claim came in twice, ten minutes apart, from the same address for the same place, and made two cards. Rejecting the spare would have emailed "we could not confirm the claim", so it was closed by hand (status abandoned, no email). Jonathan: "yes please add that". start_claim now hands back the first claim when a free claim from the same email for the same space (same listing; for a new space the same Google place, or failing that the same name) is still waiting: the form shows its usual thank-you page and no second card, email or phone notice is made ('already': true in the reply). Tested in a rolled-back transaction: a repeat (email in other case) returned the first claim; a different space still made a new one.

## 14 Dec 2026: "compare" preview on listing pages (migration 407)
Jonathan asked how visitors use the coworking pages. 83% of visits that land on a listing leave from it, 3% use "Also in <area>", and half of listing traffic is cafe pages, which lead nowhere. He was shown three mock-ups and asked "what would trip advisor do"; decision ("yes, go for it"): the space's own page stays its own, comparing happens on the area page, and cafe pages send visitors on to coworking spaces.
- Behind a switch, off for visitors: ...?compare=1 turns it on in that browser, ?compare=0 off.
- Coworking page: one line under the facts, "Compare with N more coworking spaces in <area>", linking to the area's own page (/locations/<slug>). "Also in <area>" stays at the bottom, as decided on 26 Nov.
- Cafe page: "Coworking spaces near <cafe>" after What's here, up to 3 within 5 km.
- Every row of other spaces: Nomadwise Premium first, marked Featured; each card shows its Wi-Fi speed.
- A Premium page still shows no other space and no compare line.
- New function page_nearby_plus(slug) (same, cowork, area). page_nearby is unchanged, so the live page and the "also send your request" offer are as before.
- Counted: compare_link_shown, compare_link_click, cowork_row_shown, nearby_click with kind "cowork".

## 14 Dec 2026: compare preview, the link opens on coworking only; photo arrows on the cards
Jonathan, looking at the preview: the compare line "just takes the user to the uluwatu locations page, with everything selected", and on the rows of other spaces "is it possible to have there be left and right arrows on each here, so a user could flick between photos".
- The line now links to /locations/<slug>?type=coworking. The area page reads ?type=coworking or ?type=cafe and opens with that kind chosen (the chip shows as on, and can be taken off). No other page uses the address yet.
- In the preview, each card in "Also in <area>" and in the cafe page's coworking row takes that page's own photos (up to 8) and gets a previous and a next arrow: 8px corners, shown on hover on a computer, always on a phone. A press changes the photo and does not open the space. Counted as nearby_photo.

## 14 Dec 2026: cafe pages on a phone, one "Good to know" card under the map (compare preview)
Jonathan, on a phone screenshot of The Cashew Tree (two round icons with no words, then a plain "Prices" list): "can we make this area better on mobile for users". Shown now / A (labelled buttons, prices card) / B (one card); he chose B: "option B is really good".
- Behind the same switch as the compare preview (?compare=1), cafe pages, phones only (767px and under). Computers are unchanged.
- One card, "Good to know": WiFi (speed, or "Not tested yet", with a "Test it" button that opens the same test as the WiFi card), Cappuccino, Food. A row with nothing to show is left out.
- The WiFi card and the old Prices list are hidden on a phone when the card is there. The two round icons (the space's link and Google Maps) are hidden only when the page has its "Visit <name>" box, which already carries Get directions and Visit website.
- Counted: good_to_know_wifi_test.
- Also: the nearby cards say "WiFi", as the rest of the site does (they said "Wi-Fi").
- Same day, found on the live check: the Food row read the whole cell, which also holds a hidden "(click to add)" link, so it would have shown "$$(click to add)". It now reads the value alone, and shows no Food row when the value is empty.

## 14 Dec 2026: the compare changes are live for all visitors
Jonathan, after looking at the preview on computer and phone: "yes switch on for all visitors". CMP is now on by default in prices.js: the compare line on coworking pages, coworking spaces on cafe pages, Premium first with Featured, WiFi and photo arrows on the nearby cards, and the "Good to know" card on cafe pages on a phone. ...?compare=0 switches them off in one browser, ?compare=1 back on; setting CMP to false takes them off for everyone. A Premium page still shows no other space.

## 15 Dec 2026: main photos cut from the middle again, as in the control centre
Jonathan, on Living On Air Kertasari (photo 2 showed only the thatched roof): "this photo doesnt look good on live ... I want it to present like in control centre". The rule of 11 Dec (changes 339 and 341) cut tall photos from the top and zoomed in up to 1.3 times, for NODE Bali's posters with a text banner at the bottom. For an ordinary tall photo that keeps the ceiling and loses the subject. The listing page's main photos (computer grid and the phone row) and the Owner account's preview now cut every photo from the middle, as the control centre's photo editor shows them; v2TallPhotos is no longer called. The prices box keeps its top cut for product posters. Text on a photo is now steered by the owner guidance and the founder's photo editor, not by the crop.

## 15 Dec 2026: Claude looks up each candidate ahead of Jonathan (migration 408)

On the Candidates "Strongest, one at a time" card Jonathan was opening the reviews for a mention of laptops, then searching Google to see whether a place is really a coworking space. Now Claude does that first: the card asks for the place in front and the next four, Claude searches the web (one search, two at most) and reads one page at most, and the card shows Yes (green), No (red) or Not sure (amber) with a short quote and where it came from. Each place is checked once (once more after an error). At most 40 checks a day, on the Claude account, about 5 to 10 US cents each. The key facts stay below the answer. Answers the card did not wait for are read in by the candidate-check-collect job every 5 minutes.

## 16 Dec 2026: brands that asked never to be listed (migration 409)

Attendant Coffee Roasters asked to be taken off "all locations". Their pages came down the same day, but three more branches were already waiting among the candidates and the nightly search could find new ones. New table brand_blocks, matched on the start of a place's name ('attendant coffee'). Every candidate of a blocked brand is dismissed ("owner asked to be removed"), now and whenever one is found, so it never reaches the Candidates list or the Claude check; and a new space of a blocked brand cannot be made from any route. To lift a block, delete its row.

## 16 Dec 2026: the site chat says yes when a business asks to come off (migration 410)

After the Attendant chat ("I can't remove listings from here" read as a brush-off), the chat assistant has a rule: when someone who runs a place asks for it to be taken off, or is unhappy with how it is shown, say yes straight away, ask only for the business and the city if missing, contact details optional, say Jonathan will take it off as soon as possible. No claim link, no arguing. Wording approved by Jonathan.

## 16 Dec 2026: "Own or manage this space? Claim it for free or send us a message"

The claim line on listing pages (prices.js v2Claim) said "Run this space? Claim it for free", which only speaks to owners who want the page. Attendant Coffee Roasters, who wanted it gone, found only the chat on About Us. Wording chosen by Jonathan; no word of removing. "Send us a message" opens the site chat (new window.nwChatOpen in chat.js, which mounts the chat on a listing page too, where the bubble no longer shows by itself); without the chat it goes to About Us.

## 17 Dec 2026: owners change their own name, we approve it (migration 411)

After The Spot asked to be renamed The Spot Lombok (a message, then five hand edits on the page). Owner account, Settings > Your space: Name has Change (location stays a request). The owner types the new name and presses Send for checking; it shows "Waiting for Nomadwise approval: <name>". The control centre shows it under Owner changes (old name struck through, the new one beside it). Approve sets venues.name and asks for the page sync, which puts the name on the page's name, heading, title tag, meta description and prices heading (webflow_sync.rename_fields, only while venues.name_page_from is set); the slug stays. Reject needs a note, which reaches the owner in the usual "A quick note about your changes" email; Approve sends the usual "Your changes are on the page" email. Mock-up and wording approved by Jonathan.

## 17 Dec 2026: "Popular with people working on laptops" under a cafe's name (migration 412)

Option A (under the title), soft grey like the facts below, wording 2; mock-ups approved by Jonathan. Only on cafes where we know people work there on a laptop: a WiFi speed on the page (Jonathan's rule), an owner, a Google review we read that mentions working there, or a visitor who confirmed laptops are allowed; never where laptops_allowed is false. page_wifi(slug) returns 'work'; prices.js (v2WorkLine) draws the line. 357 of 646 cafe pages on 17 Dec (86 cafes hold a WiFi speed of 0, which the page shows as no speed, so they do not count).

## 18 Dec 2026: no "|" in a space's name (migration 413)

Jonathan, on "FutureWard - Central | 共享辦公室出租 Coworking Space": whenever there is a | in the name, remove it. What follows a "|" on Google is keywords, not the name, so the name is what comes before the first "|" (strip_name_pipe). Used by tidy_space_name (Queue for the site) and a before-insert trigger on venues, so no route saves one. The spaces not yet on the site were tidied (JustCo 點石大樓, NICNOA & Co Glockenbach, FutureWard - Central). The 15 live pages with a "|" are renamed one by one with Jonathan's OK, through the rename path of migration 411.

## 18 Dec 2026: candidate check room (migration 414)

4 of the first 38 Claude candidate checks came back "No clear answer": each hit the 1,000 output limit before writing text. Raised to 2,000 (applied straight away; the file keeps the record).

## 18 Dec 2026: owners' pages carry up to ten photos (migration 415)

Agreed 11 Dec (listings/2026-12-11-owner-photos-range-and-ten.md), go given 18 Dec. Owner account: the editor's ten all go on the page (_pageMax 10; at least five kept on a page with five, _keepMin). Guidance above the photos in Jonathan's approved wording, and a nudge at save when a tall photo is among the first three ("Your first three photos will be cut to a wide shape on your page. Move a wide photo to the front?", Change the order or Save anyway). owner_first_photos keeps ten. Webflow's Images entry still holds five; page_more_photos(slug) gives photos 6 to 10 and prices.js adds them to the viewer and its "Show all N photos" buttons. The founder Edit photos page still edits five; on an owner's page it keeps the owner's photos 6 to 10 (admin_owner_photos_set). The Owner changes card compares up to ten.

## 18 Dec 2026: Edit page for founders, and cafes to check for laptops (migration 416)

Mock-ups approved by Jonathan. Edit page (Pages, search result, owner's pages): description, website, Instagram, WhatsApp, where requests go and, on Premium pages, the message on the page. Written where the owner's edits go (owner_content and the venue's columns) and into an open draft of theirs, so the owner sees it; no email (Jonathan's choice); prices stay in Price check. Cafes to check (Quality): live cafe pages without "Popular with people working on laptops", one at a time, the WiFi-speed-0 ones first. People work here sets laptops_checked = 'work' (the line shows, via cafe_work_proof, now used by page_wifi). Not for laptops sets laptops_allowed = false (the line never shows; the page stays). Skip brings it back in 30 days. 292 to check on 18 Dec: the 86 with a speed of 0 and 206 with no speed at all.

## 21 Dec 2026: area pages with no space yet, the old form, and searches kept (migration 417)

Approved by Jonathan after the mock-up on Tottenham Court Road ("go ahead, this all sounds great"). 61 of 578 /locations pages had no live space and kept the old design, whose search box sent the page's Webflow "Email Form" to hello@ on Enter (11 emails). Now: the website push run looks up each such area's centre once on Google (Geocoding, $5 per 1,000 list price; Text Search with only the position if Geocoding is refused for the key), checked against the middle of the region's spaces (over 40 km = wrong match, kept as 'far', not used). locations.js asks page_area_centre(slug) and draws the new design with the nearest spaces (up to 12 within 3 km, else the 6 nearest within 25 km), nearest first, "N nearby spaces", a red-tint note ("No spaces listed in <area> yet. These are the nearest, a few minutes away in A, B and C. Each card shows how far it is.") and a red walking time under each name (straight line plus a fifth, 80 m a minute; over 45 minutes in km). crumb.js stops any submit of a form that holds the page's filters on area, region and country pages (the newsletter forms are not touched). Every search typed in the new design is kept in area_searches (page_search_log: after 1.5 s of no typing or on Enter, with the number of results; at most 3,000 a day) and sent to PostHog as location_search / region_search / country_search; admin_area_searches(days) reads them. locations.js now gets the database address and key from the build like crumb.js.

## 21 Dec 2026: area mistakes are stopped and checked daily (migration 418)

Jonathan: "can you always make sure that these slug mistakes dont happen" (after "Liverpool Streeet" and "Spinningfields, London"). A new area asked for in the control centre is refused, with the reason shown, when its name is one letter off an area already in that city or the same once accents and German spellings are set aside (names differing only in a number are fine), or when its space is more than 25 km from the city's other spaces (median) and another of our cities is at least three times nearer, or more than 150 km away. Every morning at 07:17 UTC the same checks run over all areas and live spaces (also catching areas made by hand in Webflow and spaces matched to the wrong Google place); new problems ping Jonathan's phone once; admin_area_problems() lists open ones, admin_area_problem_dismiss(key) closes one. Fixed the same day: Wizu Workspace One Embankment moved from Oxford to Leeds; Lumen Cafe pointed at its real Budapest Google place (it had a Colorado one); Engelnest moved from the duplicate Schoeneberg page to Schoneberg; redirects for Spinningfields (London to Manchester) and Liverpool Streeet. Open: Empress Coffee (Vienna) is now "The Truth Kaiserstraße" on Google.

## 21 Dec 2026: the morning area check also covers areas in another city and addresses naming another city (migration 419)

Found while reviewing: Herr Sonnenschein and SpecOps network (Muenster) were on Berlin's Mitte page, Teak Food&Bar (Split) on Bratislava's Old Town, Designers Hub (Ho Chi Minh City) on Budapest's District 7; Industrious Windmill Green, Beehive Lofts and the Ancoats area (Manchester) had england-london- addresses, Yolk House Farringdon (London) an england-brighton- one. All fixed the same day (new HCMC District 7 area made; the four addresses changed with redirects added by Jonathan). The check now reports both kinds.

## 23 Dec 2026: a WiFi test on mobile data never goes on the page (migration 423)

Jonathan ran "Test the WiFi" outside Paludan Bog & Cafe on his phone's mobile data; the location check passed and 82 Mbps went on the page (iPhones do not tell a web page WiFi from mobile data). page_wifi_test now looks up the network of the visitor's address once on ipapi.is (free, no key; 3 second limit; the address is not kept, only the network's name in visitor_wifi_tests.network). A mobile network (hostname or company naming mobile, cellular, LTE, 3G/4G/5G, selular and similar, or an ASN in public.mobile_networks) gives verdict mobile_data, so the speed is not used and the visitor sees the existing "You seem to be on mobile data" message. No answer from the lookup: judged as before, network_mobile left empty. Paludan's 82 Mbps was taken off (database and Webflow).

## 23 Dec 2026: tick box before the WiFi test

Approved by Jonathan from the mock-up. The test pop-up now says "This measures <space>'s WiFi, so join it first. A test on mobile data can't go on the page." and Start the test only works once "I'm connected to <space>'s WiFi" is ticked. Works with migration 423's network check.

## 23 Dec 2026: Coworking & cafes / Coliving switch in the control centre (migration 432)

Jonathan: "nomadmaps control centre needs updating, so that it's possible to flick between adding coworking/cafe spaces and coliving spaces"; mock-up approved ("yup thats good"). Under Owners / Pages, Pages has two buttons, each with what waits there. Coworking & cafes shows the steps as before without coliving homes. Coliving shows its own steps in one row: Found, Checked, Ready to approve, Approved, Page to approve (the page's own approval), In Webflow, Live, Turned down; New spaces, Preparing and Blocked join it only when a coliving home is there. The old Coliving entry at the end of the row is gone. "+ Add a home" (name, town, country, website) puts a home in Found for Claude to check; refused when that name is already listed in that town, or its web page is one listed home's in that town (a page several homes share, as with Haaus, is not a match). A step opened from the Today line shows the coliving side only when nothing but coliving homes wait there.

## 23 Dec 2026: coliving checks are held by money, not by days (migration 433)

Jonathan: "if the max is $18, go ahead and systematically do them all. I want to get to at least 100 coliving spaces listed, fully fleshed out and accurate and high quality in terms of images etc." The 15 a day is gone. sync_settings 'coliving_checks' holds spend_cap_usd (20.79: $18 on top of the $2.79 already spent); a check that could pass it is refused. The runner (cron coliving-check-hourly, now every three minutes) keeps ten out at once and stops itself when all are answered or the money is used. KoHub turned down: its founder asked on 21 Nov 2026 not to be listed.

## 23 Dec 2026: our own copies of coliving photos (migration 434)

webflow_homes.py keeps WebP copies of every non-Haaus home's photos and room photos in web-photos, so a page does not lose them when the home redoes its site; coliving_homes.photos_from says where each came from and its size there. Room prices in pounds and dollars show their signs.

## 23 Dec 2026: coliving rooms priced by the night or week (migration 435)

Many homes publish a price a night at their monthly rate (Ecoisleta: 35.50 euros a night on a stay of a month). coliving_rooms.per is month (as before), week or night, and pages show the price as the home writes it: "35.50 euros a night". Never multiplied into a month. In coliving_list 'p' stays the lowest MONTHLY price; a home with none gives 'q' and 'u2' (the lowest other price and its unit), so anything that only knows 'p' says "Ask for prices" rather than a wrong month price.

## 24 Dec 2026: coliving has coworking's three levels, and its own Sitemap step (migration 438)

Jonathan: "i want there to be consistency with the structures of region pages and location pages within the coliving side of things, compared with coworking". coliving_places rows have a level (country, region, location) and the row above; coliving_levels_fill() works them out from the homes, so nobody keeps them. Addresses: /coliving/spain, /coliving/barcelona, /coliving/barcelona-sant-andreu. Headings and breadcrumb follow the coworking pages (Coliving > Spain > Barcelona > Sant Andreu, the last one opens the others beside it). A page of its own from five homes; a country needs them in two regions. An area takes the coworking Location's name where there is one.

"in nomadmaps control centre, within the coworking & cafes pages area, in the sitemap there are sitemap entries for coliving spaces, when i dont think they should be there anymore". They sit under Coliving > Sitemap now (homes and place pages), and their entries are written with /coliving/: the old list wrote /coworking/.

## 24 Dec 2026: past 100 coliving homes, and Outsite read again every week (migration 440)

Jonathan: "all of the colivings that are within the control centre to be approved, these are for you to work through, and to only decide once you have high confidence." Each home was read on its own website and every photo looked at by eye before it was approved. Left out: homes with no price for a private room, rooms under 7 square metres, and homes under 4.0 on Google. 26 are Outsite houses that anyone can book; the ones for Outsite members only are not listed. Outsite writes each home as a plain page for readers (outsite.co/locations/<home>.md), so scripts/coliving_outsite.py reads five a morning from coliving_refresh.py, puts prices right and adds what changed to the Monday email. The other homes have no reader yet.

## One page width for the whole site (25 Dec 2026)

Jonathan: every page should be as wide as the header and footer. From
992px up, city, country, area, listing, coliving and /workspace pages
start and end where the header's logo and menu do: 1152px at most, 24px
each side. The numbers are in prices.js, locations.js and
coliving-dir.js. This replaces the 1320px laptop width of Nov and Dec.
Blog pages are not touched.

## 26 Dec 2026: page counts leave out crawler networks (migration 453)

Jonathan: "Yes please", to stopping automated visits being counted in
Nomad Maps view numbers. From 19 to 24 Dec a crawler on a Singapore
cloud network (ACEVILLE PTE. LTD., 43.172.x and 43.173.x) opened about
150 listing pages a day, each from a new address with an ordinary
Windows Chrome user agent, and stayed past the 5 second rule. Views
read 110 to 200 a day against a normal 40 to 90. page_hit now refuses a
hit from any network in the table page_hit_skip_networks (data-centre
ranges only). To leave out another network, add a row to that table.
The counts already stored for 19 to 24 Dec are not changed.

## 30 Dec 2026: "Opening soon" for a space that is not open yet (migration 475)

Nomads Padel Village (Canggu) was claimed before it opened and its page took requests. Mock-up approved by Jonathan ("yes, build it"). venues.opening_soon, with opens_on when the day is known; read through opening_now(). Switch: Pages, search, "Open or closed?". The page shows a notice, a box with the website and the other spaces in the area, and no request box, hours, directions or WiFi test (prices.js v2Opening; ?opening=1 shows it on any page). Cards say "Opening soon" after the next build. It ends by itself on the opening day, when the owner says "We are open now" (owner account, where "Closing for a while?" is), or when Google goes from temporarily closed to open and no day was given.

## 30 Dec 2026: "Temporarily closed" on a page when Google says so (migration 476)

After the 20 pages Google had as temporarily closed were checked by hand (8 retired, 2 open again, 10 left), Jonathan said ok to a notice on the 10 with no request box, coming off when Google shows them open. It follows venues.business_status by itself (shut_now()), so a page the nightly check newly finds closed gets it too. Not on a page with an owner, nor where one of us answered "still open" in Quality > Closed. Same layout as "Opening soon" (v2Opening in prices.js; ?shut=1 shows it).

## 2 Jan 2027: a copy of replies to requests (migrations 484 and 485)

Jonathan: "If we're able to see the conversation it gives us a much stronger case that we've brought the customer to the coliving provider". The reply to a request is addressed to the guest and to spaces@nomadwise.io, for coliving, cafes and coworking. Both emails, the request forms and the Privacy Policy say so. Mail to spaces@ already reaches chat_inbound; enquiry_reply_in files it on its request (enquiry_replies), pings the phones and shows it under "Replies to requests". The same email through two inboxes counts once. A coliving guest whose home has answered is not asked "Have you heard back?". Kept 24 months. Off: `update sync_settings set value = '{"coliving": false, "coworking": false}' where key = 'reply_copies'` (then take the line off the forms too).

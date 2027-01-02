# A request for a room, from start to end (migration 443, 24 Dec 2026)

For coliving homes only. Cafes and coworking spaces are as before.

| When | Guest | Home | Us |
|---|---|---|---|
| Guest presses Send | "Your request is with THE-IF": what they asked, what happens next | "Nomadwise: Maya would like a room at THE-IF, from 1 Mar": the whole request, answer goes to the guest | phone |
| 3 days later | "Have you heard back?" (one email, however many homes) | nothing | |
| Guest taps Not yet | sees other homes nearby | one reminder, never two | phone |
| Guest taps booked | "enjoy your stay" | nothing | phone |
| 2 weeks after "they replied" | "Did you find your room?" | nothing | |

- The home's address: the owner's, or `coliving_homes.requests_to` (read on
  the home's own website, date in `requests_checked_on`). With neither, the
  request waits in Enquiries to be passed on, and the guest is told so.
- The page behind the button: `app/web/heard/`, `nomadmaps.io/heard/?k=<token>`.
- Words: `coliving_home_email`, `coliving_guest_email`, `coliving_checkins_run`.
- Off: `update sync_settings set value = '{"on": false}' where key = 'coliving_requests'`.
- What came of each request: `coliving_requests` (guest_answer, home_answer).
- A copy of the home's answer comes to us too (migrations 484 and 485, 2 Jan
  2027): table `enquiry_replies`, switch `reply_copies` in sync_settings.

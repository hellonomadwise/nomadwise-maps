/**
 * directory_google: Search Console numbers for the directory pages
 * (nomadwise.io/country/, /region/, /locations/ and /workspace/) into
 * Supabase, alongside the listing pages (migration gsc_directory_pages,
 * 14 Dec 2026).
 *
 * Lives in the "Nomadwise GSC feed" sheet's Apps Script as its own
 * file, next to listing_google. Uses the same Script Property,
 * SUPABASE_SECRET_KEY, so there is nothing new to set.
 *
 * Run once, by hand:   setupDirectoryGoogle  (the last 16 months, then
 *                      every morning at about 06:55)
 * Every morning:       pullDirectoryGoogle  (last 10 days + searches)
 *
 * Writes nothing to the sheet except a stamp on the tab
 * "directory_google", so a stopped refresh is easy to spot.
 */

var DG_SITE = 'sc-domain:nomadwise.io';
var DG_SUPABASE = 'https://xclqfbuwrijpwtgbvrim.supabase.co';
var DG_PAGES = 'nomadwise\\.io/(country|region|locations|workspace)/';

function dgKey_() {
  var k = PropertiesService.getScriptProperties().getProperty('SUPABASE_SECRET_KEY');
  if (!k) throw new Error('Add the Script Property SUPABASE_SECRET_KEY first.');
  return k;
}

function dgDay_(d) {
  return Utilities.formatDate(d, 'UTC', 'yyyy-MM-dd');
}

/** Search Console rows for directory pages, all pages of results. */
function dgQuery_(start, end, dims) {
  var url = 'https://searchconsole.googleapis.com/webmasters/v3/sites/' +
    encodeURIComponent(DG_SITE) + '/searchAnalytics/query';
  var rows = [];
  var startRow = 0;
  while (true) {
    var body = {
      startDate: start,
      endDate: end,
      dimensions: dims,
      type: 'web',
      dataState: 'final',
      rowLimit: 25000,
      startRow: startRow,
      dimensionFilterGroups: [{ filters: [{
        dimension: 'page', operator: 'includingRegex', expression: DG_PAGES }] }]
    };
    var res = UrlFetchApp.fetch(url, {
      method: 'post',
      contentType: 'application/json',
      headers: { Authorization: 'Bearer ' + ScriptApp.getOAuthToken() },
      payload: JSON.stringify(body),
      muteHttpExceptions: true
    });
    if (res.getResponseCode() !== 200) {
      throw new Error('Search Console: ' + res.getResponseCode() + ' ' + res.getContentText().slice(0, 300));
    }
    var got = JSON.parse(res.getContentText()).rows || [];
    rows = rows.concat(got);
    if (got.length < 25000) break;
    startRow += 25000;
  }
  return rows;
}

/** Sends day rows (and optionally searches) to Supabase. */
function dgSend_(days, queries) {
  var payload = { p_days: days };
  if (queries) payload.p_queries = queries;
  var res = UrlFetchApp.fetch(DG_SUPABASE + '/rest/v1/rpc/gsc_directory_import', {
    method: 'post',
    contentType: 'application/json',
    headers: { apikey: dgKey_() },
    payload: JSON.stringify(payload),
    muteHttpExceptions: true
  });
  if (res.getResponseCode() !== 200) {
    throw new Error('Supabase: ' + res.getResponseCode() + ' ' + res.getContentText().slice(0, 300));
  }
  return JSON.parse(res.getContentText());
}

function dgDays_(start, end) {
  return dgQuery_(start, end, ['page', 'date']).map(function (r) {
    return { page: r.keys[0], day: r.keys[1], impressions: r.impressions, clicks: r.clicks };
  });
}

function dgStamp_(text) {
  var ss = SpreadsheetApp.getActive();
  var sh = ss.getSheetByName('directory_google') || ss.insertSheet('directory_google');
  sh.getRange(1, 1, 1, 2).setValues([['directory_google', 'Updated ' +
    Utilities.formatDate(new Date(), 'Europe/London', 'yyyy-MM-dd HH:mm') + ' ' + text]]);
}

/** Every morning: the last 10 final days, and the searches of the last 90. */
function pullDirectoryGoogle() {
  var end = new Date(Date.now() - 3 * 86400000);
  var from = new Date(end.getTime() - 9 * 86400000);
  var from90 = new Date(end.getTime() - 89 * 86400000);
  var days = dgDays_(dgDay_(from), dgDay_(end));
  var queries = dgQuery_(dgDay_(from90), dgDay_(end), ['page', 'query']).map(function (r) {
    return { page: r.keys[0], query: r.keys[1], impressions: r.impressions, clicks: r.clicks };
  });
  var out = dgSend_(days, queries);
  dgStamp_('(' + out.day_rows + ' day rows, ' + out.pages + ' pages, ' +
    out.query_rows + ' searches, up to ' + out.last_day + ')');
}

/** Once: the last 16 months, then the morning trigger. */
function setupDirectoryGoogle() {
  var end = new Date(Date.now() - 3 * 86400000);
  var total = 0;
  for (var m = 0; m < 16; m++) {
    var to = new Date(end.getTime() - m * 30 * 86400000);
    var from = new Date(to.getTime() - 29 * 86400000);
    var days = dgDays_(dgDay_(from), dgDay_(to));
    if (days.length) total += dgSend_(days, null).day_rows;
  }
  pullDirectoryGoogle();
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'pullDirectoryGoogle') ScriptApp.deleteTrigger(t);
  });
  ScriptApp.newTrigger('pullDirectoryGoogle').timeBased().atHour(6).nearMinute(55)
    .everyDays(1).inTimezone('Europe/London').create();
  dgStamp_('(set up: ' + total + ' day rows over 16 months; every morning from now)');
}

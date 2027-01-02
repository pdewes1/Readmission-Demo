-- 04b  Clinical notes: finds five coded findings in free text. Run after 04 and before 05.
-- The note text never leaves SILVER. Only a fixed sentence for each finding becomes a fact.
-- Phrase matching with negation, not a language model: Snowflake's AI functions are not available to trial accounts.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

create or replace table ref.note_finding (finding_code varchar, label varchar);
insert into ref.note_finding values
 ('NO_SCALE','no scale at home'),
 ('NOT_TAKING','not taking a prescribed medicine'),
 ('SWELLING','leg or ankle swelling'),
 ('ORTHOPNEA','short of breath lying flat'),
 ('LIVES_ALONE','lives alone');

create or replace function silver.find_in_note(note varchar)
returns array language javascript as
$$
// [pattern, can a negation word cancel it?]
const RULES = {
  NO_SCALE:    [/(no|without a|does not (have|own) a|doesn't (have|own) a|needs a|lacks a) (working |bathroom |home )?scale|scale is (broken|not working)/, false],
  NOT_TAKING:  [/(?<!\bnot )(?<!\bnever )(stopped|quit|skipp(ed|ing)|ran out of|has not (taken|refilled|filled)|not taking|missed (doses|a dose|several doses)|never (started|filled|picked up))\b.{0,40}\b(pill|pills|medicine|medicines|medication|medications|dose|doses|furosemide|torsemide|lisinopril|losartan|sacubitril|carvedilol|metoprolol|spironolactone|empagliflozin|dapagliflozin)/, false],
  SWELLING:    [/((leg|legs|ankle|ankles|feet|foot)\b.{0,25}\b(swell\w*|swollen|puffy)|(swell\w*|swollen|puffy|edema)\b.{0,25}\b(leg|legs|ankle|ankles|feet|foot))/, true],
  ORTHOPNEA:   [/(short(ness)? of breath|can't breathe|cannot breathe|trouble breathing|breathless)\b.{0,25}\b(lying|flat|lies|laying)|sleep(s|ing) (upright|in (a|the) (recliner|chair))/, true],
  LIVES_ALONE: [/lives (alone|by (him|her|them)sel(f|ves)|on (his|her|their) own)/, true]
};
const NEGATED = /\b(no|not|denies|denied|without|never|negative for|resolved|none)\b/;
const ENDED = /\b(has|have|had|is|are) (now )?(resolved|gone|cleared)\b/;
const NOT_NOW = /\b(last (year|month|summer|winter|spring|fall)|years ago|months ago|history of|used to|if|in case|watch for|call us)\b/;
const NOT_PATIENT = /\b(mother|father|brother|sister|neighbor|husband|wife|spouse)('s)? (has|had|lives|stopped|is|was|legs|ankles)\b/;

function findInNote(note) {
  const found = [], seen = {};
  for (const sentence of (note || '').split(/(?<=[.!?;])\s+|\n+/)) {
    const low = sentence.toLowerCase().replace(/\u2019/g, "'");
    if (NOT_NOW.test(low) || NOT_PATIENT.test(low)) continue;
    for (const code in RULES) {
      const m = RULES[code][0].exec(low);
      if (!m || seen[code]) continue;
      // A negation word cancels the finding when it comes before or inside it in the same clause.
      const clause = low.slice(0, m.index).split(/,? but |, and now /).pop();
      if (RULES[code][1] && (NEGATED.test(clause + m[0]) || ENDED.test(low.slice(m.index)))) continue;
      seen[code] = true;
      found.push({FINDING_CODE: code, QUOTE: sentence.trim().slice(0, 200)});
    }
  }
  return found;
}

return findInNote(NOTE);
$$;

create or replace view silver.note_finding as
select n.note_id, n.patient_id, n.note_date, r.finding_code, r.label, f.value:QUOTE::varchar as quote
from silver.note_t n, lateral flatten(input => silver.find_in_note(n.note_text)) f, ref.note_finding r
where r.finding_code = f.value:FINDING_CODE::varchar;
create or replace table silver.note_finding_t as select * from silver.note_finding;

-- Labelled sentences for 08. TUNED ones shaped the phrases. UNSEEN ones were written afterwards and scored once before any fix.
create or replace table seed.note_test (test_id int, test_set varchar, note_text varchar, expected varchar);
insert into seed.note_test values
 (1,'TUNED','Both ankles are swollen today.','SWELLING'),
 (2,'TUNED','No swelling in the legs.',''),
 (3,'TUNED','Denies ankle swelling but is short of breath lying flat.','ORTHOPNEA'),
 (4,'TUNED','Patient sleeps in a recliner.','ORTHOPNEA'),
 (5,'TUNED','Sleeping on one pillow, no shortness of breath lying down.',''),
 (6,'TUNED','Lives alone on the third floor.','LIVES_ALONE'),
 (7,'TUNED','Lives with daughter.',''),
 (8,'TUNED','Does not live alone.',''),
 (9,'TUNED','Does not own a scale.','NO_SCALE'),
 (10,'TUNED','Weighs every morning on a home scale.',''),
 (11,'TUNED','Scale is broken.','NO_SCALE'),
 (12,'TUNED','Stopped the furosemide on Monday because of cramps.','NOT_TAKING'),
 (13,'TUNED','Taking all medicines as directed.',''),
 (14,'TUNED','Has not stopped any medicines.',''),
 (15,'TUNED','Never picked up the new medication from the pharmacy.','NOT_TAKING'),
 (16,'TUNED','Cannot afford the new pills so is taking them every other day.','NOT_TAKING'),
 (17,'TUNED','Mother had swollen legs before she died.',''),
 (18,'TUNED','Ankles were swollen last year, none now.',''),
 (19,'TUNED','Told to call us if legs become swollen.',''),
 (20,'TUNED','Feet are puffy by the evening.','SWELLING'),
 (21,'TUNED','Needs a scale and lives by herself.','LIVES_ALONE,NO_SCALE'),
 (22,'TUNED','Gets winded when she lies down at night.','ORTHOPNEA'),
 (23,'TUNED','Leg swelling has resolved.',''),
 (24,'TUNED','Ran out of carvedilol; ankles look fine.','NOT_TAKING'),
 (25,'UNSEEN','Edema in both feet since the weekend.','SWELLING'),
 (26,'UNSEEN','No edema of the ankles.',''),
 (27,'UNSEEN','Skipped her furosemide twice this week.','NOT_TAKING'),
 (28,'UNSEEN','Did not skip any doses.',''),
 (29,'UNSEEN','Uses the scale at her daughter''s house.',''),
 (30,'UNSEEN','Without a scale until Tuesday.','NO_SCALE'),
 (31,'UNSEEN','He lives on his own since March.','LIVES_ALONE'),
 (32,'UNSEEN','Husband lives alone in another state.',''),
 (33,'UNSEEN','Trouble breathing when flat, so he naps in a chair.','ORTHOPNEA'),
 (34,'UNSEEN','Denies trouble breathing when lying flat.',''),
 (35,'UNSEEN','Legs are not swollen.',''),
 (36,'UNSEEN','Has not refilled the losartan.','NOT_TAKING'),
 (37,'UNSEEN','Was told to stop ibuprofen and did.',''),
 (38,'UNSEEN','Ankle swelling is gone since the dose change.',''),
 (39,'UNSEEN','Breathing is fine, but the ankles are puffy.','SWELLING'),
 (40,'UNSEEN','Patient forgot his evening pills for three days.','NOT_TAKING');

-- 05  LACE, care gaps, worklist and cited facts.
-- Demo logic. Weights, code mappings and thresholds need review by a clinician before any real use.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

-- LACE comorbidity points, mapped from ICD-10-CM prefixes. The code mapping is simplified for the demo.
create or replace table ref.lace_comorbidity (code_prefix varchar, family varchar, points int);
insert into ref.lace_comorbidity values
 ('I21','Prior heart attack',1),('I25.2','Prior heart attack',1),
 ('I63','Cerebrovascular disease',1),('I73.9','Peripheral vascular disease',1),
 ('I50','Heart failure',2),
 ('E11.9','Diabetes',1),('E11.2','Diabetes',2),('E11.3','Diabetes',2),('E11.4','Diabetes',2),
 ('J44','Chronic lung disease',2),
 ('N18.1','Kidney disease',2),('N18.2','Kidney disease',2),('N18.3','Kidney disease',2),
 ('N18.4','Kidney disease',4),('N18.5','Kidney disease',4),('N18.6','Kidney disease',4),
 ('F01','Dementia',3),('F03','Dementia',3),('G30','Dementia',3),
 ('C34','Cancer',2),('C50','Cancer',2),('C61','Cancer',2),('C78','Cancer',6),('C79','Cancer',6);

-- RxNorm ingredient codes for the drug classes the rules look for. A real list would be longer.
create or replace table ref.drug_class (rxcui varchar, class_code varchar, class_name varchar);
insert into ref.drug_class values
 ('29046','RAAS','ACE inhibitor, ARB or ARNI'),('52175','RAAS','ACE inhibitor, ARB or ARNI'),
 ('69749','RAAS','ACE inhibitor, ARB or ARNI'),('1656339','RAAS','ACE inhibitor, ARB or ARNI'),
 ('221124','BB','Beta blocker'),('20352','BB','Beta blocker'),
 ('9997','MRA','Mineralocorticoid antagonist'),('298869','MRA','Mineralocorticoid antagonist'),
 ('1545653','SGLT2','SGLT2 inhibitor'),('1488564','SGLT2','SGLT2 inhibitor'),
 ('4603','LOOP','Loop diuretic'),('38413','LOOP','Loop diuretic');

create or replace table ref.care_gap_rule (rule_id varchar, rule_version varchar, severity varchar, title varchar, basis varchar);
insert into ref.care_gap_rule values
 ('GAP-FU7','1.0','GAP','No follow-up visit within 7 days of discharge','2022 AHA/ACC/HFSA heart failure guideline: early follow-up after discharge'),
 ('GAP-WEIGHT','1.0','GAP','No weight recorded since discharge','Program protocol: first weight within 2 days'),
 ('GAP-GDMT','1.0','GAP','Guideline medication class missing with no recorded reason','2022 AHA/ACC/HFSA heart failure guideline: four medication classes for reduced ejection fraction'),
 ('GAP-MEDREC','1.0','GAP','Medications not reconciled since discharge','Program protocol; HEDIS transitions of care measures a similar step'),
 ('RED-WEIGHT','1.0','RED','Weight up 2.3 kg (5 lb) or more within 7 days of discharge','Program protocol: clinician to confirm the threshold'),
 ('RED-DIURETIC','1.0','RED','No active loop diuretic after a heart failure admission','Program protocol: clinician to confirm this is intended'),
 ('DATA-EF','1.0','DATA','No ejection fraction on record, so medication rules could not run','Data quality check');

-- What the guideline says, in our words, for the summary to cite. Only statements checked against a published source. A clinician should own this table.
create or replace table ref.guideline (guide_id varchar, rule_id varchar, statement varchar, source_url varchar);
insert into ref.guideline values
 ('GUIDE-FU7','GAP-FU7','2022 AHA/ACC/HFSA heart failure guideline: an early follow-up visit, generally within 7 days of discharge, is reasonable','https://eguideline.guidelinecentral.com/i/1461930/58'),
 ('GUIDE-GDMT','GAP-GDMT','2022 AHA/ACC/HFSA heart failure guideline: treatment for reduced ejection fraction includes four medication classes, which are a renin-angiotensin inhibitor, a beta blocker, a mineralocorticoid antagonist and an SGLT2 inhibitor','https://www.acc.org/latest-in-cardiology/ten-points-to-remember/2022/03/29/19/53/2022-aha-acc-hfsa-heart-failure-guideline-gl-hf');

-- Each patient's most recent completed heart failure stay.
create or replace view gold.index_discharge as
select encounter_id, patient_id, is_emergent, admit_date, discharge_date, disposition,
       datediff('day', admit_date, discharge_date) as los_days, loaded_at
from (select e.*, row_number() over (partition by patient_id order by discharge_date desc, encounter_id) as rn
      from silver.encounter_t e
      where enc_class = 'IMP' and status = 'finished' and reason_code like 'I50%') x
where rn = 1;
create or replace table gold.index_discharge_t as select * from gold.index_discharge;

-- Every emergency visit once: the hospital's own, plus visits seen only in claims.
-- A claim within a day of a recorded visit is treated as the same visit.
create or replace view gold.ed_visit as
select patient_id, encounter_id as visit_id, admit_date as visit_date, 'HOSPITAL' as seen_in
from silver.encounter_t where enc_class = 'EMER'
union all
select c.patient_id, c.claim_id, c.service_date, 'CLAIM ONLY'
from silver.claim_t c
where c.sub_type = 'emergency'
  and not exists (select 1 from silver.encounter_t e
                  where e.patient_id = c.patient_id and e.enc_class = 'EMER'
                    and abs(datediff('day', e.admit_date, c.service_date)) <= 1);
create or replace table gold.ed_visit_t as select * from gold.ed_visit;

create or replace view gold.lace_score as
with comorbid as (           -- highest points once per condition family
  select patient_id, sum(points) as pts
  from (select c.patient_id, r.family, max(r.points) as points
        from silver.condition_dx_t c join ref.lace_comorbidity r on c.code like r.code_prefix || '%'
        group by c.patient_id, r.family) f
  group by patient_id),
ed as (                      -- six months before admission; the visit that led to it does not count
  select d.patient_id, count(*) as visits
  from gold.index_discharge_t d join gold.ed_visit_t e on e.patient_id = d.patient_id
  where e.visit_date < d.admit_date
    and datediff('day', e.visit_date, d.admit_date) <= 180
  group by d.patient_id),
points as (
  select d.encounter_id, d.patient_id, d.los_days, d.is_emergent, d.loaded_at,
    coalesce(c.pts,0) as comorbidity_raw, coalesce(ed.visits,0) as ed_visits,
    case when d.los_days < 1 then 0 when d.los_days <= 3 then d.los_days
         when d.los_days <= 6 then 4 when d.los_days <= 13 then 5 else 7 end as l_pts,
    iff(d.is_emergent, 3, 0) as a_pts,
    iff(coalesce(c.pts,0) >= 4, 5, coalesce(c.pts,0)) as c_pts,
    least(coalesce(ed.visits,0), 4) as e_pts
  from gold.index_discharge_t d
  left join comorbid c on c.patient_id = d.patient_id
  left join ed on ed.patient_id = d.patient_id)
select encounter_id, patient_id, l_pts, a_pts, c_pts, e_pts,
       l_pts + a_pts + c_pts + e_pts as lace_total,
       iff(l_pts + a_pts + c_pts + e_pts >= 10, 'HIGH', 'STANDARD') as risk_tier,
       los_days, ed_visits, comorbidity_raw, is_emergent,
       'LACE-1.0' as model_version, loaded_at
from points;
create or replace table gold.lace_score_t as select * from gold.lace_score;

-- Patients to work: discharged alive in the last 30 days, not to hospice, not back in hospital.
create or replace view gold.eligible_discharge as
select d.* from gold.index_discharge_t d
where datediff('day', d.discharge_date, current_date()) between 0 and 30
  and coalesce(d.disposition,'home') not in ('hosp','exp')
  and not exists (select 1 from silver.encounter_t e
                  where e.patient_id = d.patient_id and e.enc_class = 'IMP' and e.status = 'in-progress');
create or replace table gold.eligible_discharge_t as select * from gold.eligible_discharge;

create or replace view gold.care_gap as
with ef as (
  select patient_id, obs_value as ef from (
    select o.*, row_number() over (partition by patient_id order by obs_date desc, obs_id desc) as rn
    from silver.observation_t o where loinc = '10230-1') x where rn = 1),
active_class as (
  select distinct m.patient_id, k.class_code
  from silver.medication_t m join ref.drug_class k on k.rxcui = m.rxcui
  where (m.status = 'active' and not m.do_not_perform)              -- taking it
     or (m.do_not_perform and m.reason_text is not null)),          -- or a recorded reason not to
taking_loop as (
  select distinct m.patient_id from silver.medication_t m join ref.drug_class k on k.rxcui = m.rxcui
  where k.class_code = 'LOOP' and m.status = 'active' and not m.do_not_perform),
base_weight as (
  select patient_id, obs_value as kg from (
    select o.patient_id, o.obs_value, row_number() over (partition by o.patient_id order by o.obs_date desc, o.obs_id desc) as rn
    from silver.observation_t o join gold.eligible_discharge_t d on d.patient_id = o.patient_id
    where o.loinc = '29463-7' and o.obs_date <= d.discharge_date) x where rn = 1),
later_weight as (
  select o.patient_id, max(o.obs_value) as max_kg
  from silver.observation_t o join gold.eligible_discharge_t d on d.patient_id = o.patient_id
  where o.loinc = '29463-7' and o.obs_date > d.discharge_date
    and datediff('day', d.discharge_date, o.obs_date) <= 7
  group by o.patient_id),
any_later_weight as (
  select distinct o.patient_id
  from silver.observation_t o join gold.eligible_discharge_t d on d.patient_id = o.patient_id
  where o.loinc = '29463-7' and o.obs_date > d.discharge_date),
visit_done as (
  select distinct a.patient_id
  from silver.appointment_t a join gold.eligible_discharge_t d on d.patient_id = a.patient_id
  where a.status in ('booked','arrived','fulfilled') and a.appt_date >= d.discharge_date
    and datediff('day', d.discharge_date, a.appt_date) <= 7),
medrec_done as (
  select distinct p.patient_id
  from silver.procedure_done_t p join gold.eligible_discharge_t d on d.patient_id = p.patient_id
  where p.code = '430193006' and p.done_date >= d.discharge_date),
found as (
  select d.patient_id, d.encounter_id, 'GAP-FU7' as rule_id, '' as detail_code, 'No booked or completed visit by day 7' as detail
  from gold.eligible_discharge_t d
  where not exists (select 1 from visit_done v where v.patient_id = d.patient_id)
  union all
  select d.patient_id, d.encounter_id, 'GAP-WEIGHT', '', 'No weight since discharge'
  from gold.eligible_discharge_t d
  where datediff('day', d.discharge_date, current_date()) >= 2
    and not exists (select 1 from any_later_weight w where w.patient_id = d.patient_id)
  union all
  select d.patient_id, d.encounter_id, 'GAP-GDMT', k.class_code, k.class_name || ' not active, no reason recorded'
  from gold.eligible_discharge_t d
  join ef on ef.patient_id = d.patient_id and ef.ef <= 40
  cross join (select distinct class_code, class_name from ref.drug_class where class_code <> 'LOOP') k
  where not exists (select 1 from active_class a where a.patient_id = d.patient_id and a.class_code = k.class_code)
  union all
  select d.patient_id, d.encounter_id, 'GAP-MEDREC', '', 'No reconciliation since discharge'
  from gold.eligible_discharge_t d
  where not exists (select 1 from medrec_done p where p.patient_id = d.patient_id)
  union all
  select d.patient_id, d.encounter_id, 'RED-WEIGHT', '', 'Up ' || cast(round(l.max_kg - b.kg, 1) as varchar) || ' kg since discharge'
  from gold.eligible_discharge_t d
  join base_weight b on b.patient_id = d.patient_id
  join later_weight l on l.patient_id = d.patient_id
  where l.max_kg - b.kg >= 2.3
  union all
  select d.patient_id, d.encounter_id, 'RED-DIURETIC', '', 'No active loop diuretic'
  from gold.eligible_discharge_t d
  where not exists (select 1 from taking_loop t where t.patient_id = d.patient_id)
  union all
  select d.patient_id, d.encounter_id, 'DATA-EF', '', 'No ejection fraction found'
  from gold.eligible_discharge_t d
  where not exists (select 1 from ef where ef.patient_id = d.patient_id))
select f.encounter_id || ':' || f.rule_id || iff(f.detail_code = '', '', '-' || f.detail_code) as care_gap_id,
       f.patient_id, f.encounter_id, f.rule_id, r.rule_version, r.severity, r.title, f.detail, r.basis
from found f join ref.care_gap_rule r on r.rule_id = f.rule_id;
create or replace table gold.care_gap_t as select * from gold.care_gap;

create or replace view gold.worklist as
select d.encounter_id, d.patient_id, d.discharge_date,
       datediff('day', d.discharge_date, current_date()) as days_since_discharge,
       -- Two business days: Thursday and Friday skip a weekend. Holidays are not handled.
       dateadd('day', case dayofweekiso(d.discharge_date) when 4 then 4 when 5 then 4 when 6 then 3 else 2 end, d.discharge_date) as contact_due_date,
       s.lace_total, s.risk_tier,
       coalesce(g.red_flags,0) as red_flag_count, coalesce(g.gaps,0) as care_gap_count,
       case when coalesce(g.red_flags,0) > 0 then 1 when s.risk_tier = 'HIGH' then 2 else 3 end as priority,
       d.loaded_at
from gold.eligible_discharge_t d
join gold.lace_score_t s on s.encounter_id = d.encounter_id
left join (select encounter_id, sum(iff(severity = 'RED',1,0)) as red_flags, sum(iff(severity = 'GAP',1,0)) as gaps
           from gold.care_gap_t group by encounter_id) g on g.encounter_id = d.encounter_id;
create or replace table gold.worklist_t as select * from gold.worklist;

-- One citable sentence per fact. The Apex evidence check accepts only fact_id values from this view.
create or replace view gold.fact as
select 'F-' || d.encounter_id as fact_id, d.patient_id, 'Encounter' as source_type, d.discharge_date as fact_date,
       'Heart failure stay from ' || to_char(d.admit_date,'YYYY-MM-DD') || ' to ' || to_char(d.discharge_date,'YYYY-MM-DD') as fact_text
from gold.eligible_discharge_t d
union all
select 'F-' || m.med_id, m.patient_id, 'MedicationRequest', m.start_date,
       case when m.do_not_perform then 'Not to be given: ' || m.drug_name || coalesce('. Reason: ' || m.reason_text, '')
            else m.drug_name || ', status ' || m.status end
from silver.medication_t m join gold.eligible_discharge_t d on d.patient_id = m.patient_id
union all
select 'F-' || o.obs_id, o.patient_id, 'Observation', o.obs_date,
       o.obs_name || ' ' || cast(o.obs_value as varchar) || ' ' || o.unit || ' on ' || to_char(o.obs_date,'YYYY-MM-DD')
from silver.observation_t o join gold.eligible_discharge_t d on d.patient_id = o.patient_id
union all
select 'F-' || a.appointment_id, a.patient_id, 'Appointment', a.appt_date,
       'Follow-up visit ' || a.status || ' for ' || to_char(a.appt_date,'YYYY-MM-DD')
from silver.appointment_t a join gold.eligible_discharge_t d on d.patient_id = a.patient_id
union all
-- The recorded inputs and points behind each score, so the agent can explain it without a model.
select 'F-' || d.encounter_id || ':LACE-' || v.part, d.patient_id, 'LaceScore', d.discharge_date,
       case v.part
         when 'L' then 'Length of stay: ' || s.los_days || ' days, ' || s.l_pts || ' points'
         when 'A' then 'Admitted as an emergency: ' || iff(s.is_emergent, 'yes', 'no') || ', ' || s.a_pts || ' points'
         when 'C' then 'Recorded conditions: ' || s.comorbidity_raw || ' condition points, counted as ' || s.c_pts || ' points'
         when 'E' then 'Emergency visits in the 180 days before admission: ' || s.ed_visits || ', ' || s.e_pts || ' points'
              || iff(coalesce(o.n,0) > 0, ' (' || o.n || ' seen only in claims)', '')
         else 'LACE total: ' || s.lace_total || ' points, ' || s.risk_tier || ', version ' || s.model_version end
from gold.eligible_discharge_t d
join gold.lace_score_t s on s.encounter_id = d.encounter_id
left join (select x.encounter_id, count(*) as n from gold.eligible_discharge_t x join gold.ed_visit_t v on v.patient_id = x.patient_id
           where v.seen_in = 'CLAIM ONLY' and v.visit_date < x.admit_date and datediff('day', v.visit_date, x.admit_date) <= 180
           group by x.encounter_id) o on o.encounter_id = d.encounter_id
cross join (select column1 as part from values ('L'),('A'),('C'),('E'),('TOTAL')) v
union all
select 'F-' || g.care_gap_id, g.patient_id, 'CareGapRule', current_date(),
       g.title || ': ' || g.detail || '. Basis: ' || g.basis
from gold.care_gap_t g
union all
-- One guideline statement for each kind of open gap it covers.
select distinct 'F-' || g.encounter_id || ':' || r.guide_id, g.patient_id, 'Guideline', current_date(), r.statement
from gold.care_gap_t g join ref.guideline r on r.rule_id = g.rule_id
union all
select 'F-' || v.visit_id, v.patient_id, 'Claim', v.visit_date,
       'Emergency visit at ' || c.provider || ' on ' || to_char(v.visit_date,'YYYY-MM-DD') || ', seen only in claims'
from gold.ed_visit_t v join silver.claim_t c on c.claim_id = v.visit_id
join gold.eligible_discharge_t d on d.patient_id = v.patient_id
where v.seen_in = 'CLAIM ONLY'
union all
select 'F-' || c.claim_id, c.patient_id, 'Claim', c.service_date,
       'Pharmacy claim: ' || c.item_name || ' filled on ' || to_char(c.service_date,'YYYY-MM-DD')
from silver.claim_t c join gold.eligible_discharge_t d on d.patient_id = c.patient_id
where c.claim_type = 'pharmacy'
union all
select 'F-' || s.sdoh_id, s.patient_id, 'SocialNeed', s.recorded_date,
       'Social need recorded on ' || to_char(s.recorded_date,'YYYY-MM-DD') || ': ' || s.label
from silver.sdoh_t s join gold.eligible_discharge_t d on d.patient_id = s.patient_id
union all
-- A fixed sentence, never the note's own words.
select 'F-' || n.note_id || ':' || n.finding_code, n.patient_id, 'NoteFinding', n.note_date,
       'Note of ' || to_char(n.note_date,'YYYY-MM-DD') || ' mentions: ' || n.label
from silver.note_finding_t n join gold.eligible_discharge_t d on d.patient_id = n.patient_id;
create or replace table gold.fact_t as select * from gold.fact;

-- Run after any new data, and each morning, because the rules depend on today's date.
-- INSERT OVERWRITE swaps each table in one step and keeps its grants.
create or replace procedure gold.refresh_tables() returns varchar language sql as
$$
begin
  insert overwrite into silver.patient_t select * from silver.patient;
  insert overwrite into silver.encounter_t select * from silver.encounter;
  insert overwrite into silver.condition_dx_t select * from silver.condition_dx;
  insert overwrite into silver.medication_t select * from silver.medication;
  insert overwrite into silver.observation_t select * from silver.observation;
  insert overwrite into silver.appointment_t select * from silver.appointment;
  insert overwrite into silver.procedure_done_t select * from silver.procedure_done;
  insert overwrite into silver.sdoh_t select * from silver.sdoh;
  insert overwrite into silver.claim_t select * from silver.claim;
  insert overwrite into silver.note_t select * from silver.note;
  insert overwrite into silver.note_finding_t select * from silver.note_finding;
  insert overwrite into gold.index_discharge_t select * from gold.index_discharge;
  insert overwrite into gold.ed_visit_t select * from gold.ed_visit;
  insert overwrite into gold.lace_score_t select * from gold.lace_score;
  insert overwrite into gold.eligible_discharge_t select * from gold.eligible_discharge;
  insert overwrite into gold.care_gap_t select * from gold.care_gap;
  insert overwrite into gold.worklist_t select * from gold.worklist;
  insert overwrite into gold.fact_t select * from gold.fact;
  return 'Refreshed';
end;
$$;

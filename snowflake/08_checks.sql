-- 08  Run after 02-06 and 10-11, and again on the day of a demo. Every row should say PASS.
-- Run this BEFORE the live demo script, or after its reset step.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

with expected as (
  select * from (values
    ('P001',14,'HIGH','GAP-FU7,GAP-GDMT-SGLT2,GAP-MEDREC'),
    ('P002',13,'HIGH','RED-WEIGHT'),
    ('P003',4,'STANDARD',''),
    ('P004',10,'HIGH',''),
    ('P005',9,'STANDARD',''),
    ('P006',13,'HIGH','RED-DIURETIC'),
    ('P007',null,'not listed',''),
    ('P008',null,'not listed',''),
    ('P009',10,'HIGH','GAP-FU7,GAP-WEIGHT'),
    ('P010',10,'HIGH','GAP-GDMT-BB'),
    ('P011',null,'not listed',''),
    ('P012',7,'STANDARD','DATA-EF')) as v(patient_id, lace, tier, gaps)),
gaps as (
  select patient_id, listagg(split_part(care_gap_id, ':', 2), ',') within group (order by care_gap_id) as gaps
  from gold.care_gap_t group by patient_id)
select e.patient_id, e.lace as expected_lace, w.lace_total as actual_lace, e.tier as expected_tier, w.risk_tier as actual_tier,
       e.gaps as expected_gaps, coalesce(g.gaps,'') as actual_gaps,
       iff(coalesce(e.lace,-1) = coalesce(w.lace_total,-1) and e.tier = coalesce(w.risk_tier,'not listed')
           and e.gaps = coalesce(g.gaps,''), 'PASS', 'FAIL') as result
from expected e
left join gold.worklist_t w on w.patient_id = e.patient_id
left join gaps g on g.patient_id = e.patient_id
order by e.patient_id;

-- Keys must be unique, because Data 360 asks for a primary key on each view.
select 'patient' as view_name, iff(count(*) = count(distinct patient_id), 'PASS', 'FAIL') as result from share.patient
union all select 'worklist', iff(count(*) = count(distinct encounter_id), 'PASS', 'FAIL') from share.worklist
union all select 'care_gap', iff(count(*) = count(distinct care_gap_id), 'PASS', 'FAIL') from share.care_gap
union all select 'fact', iff(count(*) = count(distinct fact_id), 'PASS', 'FAIL') from share.fact;

-- Nothing lost or misread between the sample rows, the FHIR JSON and the typed views.
select 'patients' as item, iff((select count(*) from seed.patient) = (select count(*) from silver.patient_t where birth_date is not null and phone is not null), 'PASS','FAIL') as result
union all select 'encounters', iff((select count(*) from seed.encounter) = (select count(*) from silver.encounter_t where patient_id is not null and admit_date is not null and is_emergent is not null), 'PASS','FAIL')
union all select 'conditions', iff((select count(*) from seed.condition_dx) = (select count(*) from silver.condition_dx_t where code is not null), 'PASS','FAIL')
union all select 'medications', iff((select count(*) from seed.medication) = (select count(*) from silver.medication_t where rxcui is not null and start_date is not null), 'PASS','FAIL')
union all select 'observations', iff((select sum(obs_value) from seed.observation) = (select sum(obs_value) from silver.observation_t where obs_date is not null), 'PASS','FAIL')
union all select 'appointments', iff((select count(*) from seed.appointment) = (select count(*) from silver.appointment_t where appt_date is not null), 'PASS','FAIL')
union all select 'procedures', iff((select count(*) from seed.procedure_done) = (select count(*) from silver.procedure_done_t where done_date is not null), 'PASS','FAIL');


-- Claims, social needs, notes and the de-identified view.
select 'claims read' as item, iff((select count(*) from seed.claim) = (select count(*) from silver.claim_t where service_date is not null and code is not null), 'PASS','FAIL') as result
union all select 'social needs read', iff((select count(*) from seed.sdoh) = (select count(*) from silver.sdoh_t where recorded_date is not null), 'PASS','FAIL')
union all select 'notes read', iff((select sum(length(note_text)) from seed.note) = (select sum(length(note_text)) from silver.note_t), 'PASS','FAIL')
union all select 'claim visits counted once', iff((select listagg(visit_id, ',') within group (order by visit_id) from gold.ed_visit_t where seen_in = 'CLAIM ONLY') = 'CL002,CL003', 'PASS','FAIL')
union all select 'note findings', iff((select listagg(note_id || ':' || finding_code, ',') within group (order by note_id, finding_code) from silver.note_finding_t)
   = 'N001:SWELLING,N002:ORTHOPNEA,N004:LIVES_ALONE,N006:NOT_TAKING,N009:NO_SCALE,N010:NOT_TAKING,N011:ORTHOPNEA', 'PASS','FAIL')
union all select 'guideline cited for every gap it covers', iff((select count(distinct g.encounter_id, r.guide_id) from gold.care_gap_t g join ref.guideline r on r.rule_id = g.rule_id)
    = (select count(*) from share.fact where source_type = 'Guideline') and (select count(*) from share.fact where source_type = 'Guideline') > 0, 'PASS','FAIL')
union all select 'no note text shared', iff((select count(*) from share.fact where fact_text ilike '%ignore%' or fact_text ilike '%low risk%' or fact_text ilike '%dizziness%') = 0, 'PASS','FAIL')
union all select 'deid: one row per stay', iff((select count(*) from deid.discharge) = (select count(*) from gold.index_discharge_t), 'PASS','FAIL')
union all select 'deid: ages capped at 90+', iff((select count(*) from deid.discharge where try_to_number(age) > 89) = 0 and (select count(*) from deid.discharge where age = '90+') > 0, 'PASS','FAIL')
union all select 'deid: no identifying columns', iff((select listagg(column_name, ',') within group (order by column_name) from information_schema.columns where table_schema = 'DEID')
   = 'AGE,CARE_GAPS,COMORBIDITY_POINTS,DISCHARGE_YEAR,ED_VISITS,HAS_SOCIAL_NEED,LACE_TOTAL,LOS_DAYS,RISK_TIER,SEX,STUDY_ID', 'PASS','FAIL')
union all select 'deid: study ID is not the patient key', iff((select count(*) from deid.discharge x join silver.patient_t p on x.study_id in (p.patient_id, p.patient_key, p.mrn)) = 0, 'PASS','FAIL');

-- Note extractor against labelled sentences. One miss in the tuned set is known. False findings must be 0. First-try scores on new sentences are in validation/README.md.
with got as (
  select t.test_id, listagg(f.value:FINDING_CODE::varchar, ',') within group (order by f.value:FINDING_CODE::varchar) as found
  from seed.note_test t, lateral flatten(input => silver.find_in_note(t.note_text)) f group by t.test_id)
select t.test_set, count(*) as sentences, count_if(coalesce(g.found,'') = t.expected) as correct,
       count_if(coalesce(g.found,'') <> '' and t.expected = '') as false_findings
from seed.note_test t left join got g on g.test_id = t.test_id group by t.test_set;

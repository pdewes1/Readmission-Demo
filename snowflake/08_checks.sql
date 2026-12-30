-- 08  Run after 02-06, and again on the day of a demo. Every row should say PASS.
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
    ('P010',9,'STANDARD','GAP-GDMT-BB'),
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

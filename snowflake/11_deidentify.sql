-- 11  A de-identified data set for analysts, following HIPAA Safe Harbor.
-- No names, record numbers, phones, dates more exact than a year, or ages over 89. No free text.
-- Counsel or a privacy expert should confirm it before any real use.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;
create schema if not exists DEID;

-- Random study IDs. Safe Harbor does not allow a code derived from the person's own details, which rules out patient_key.
create table if not exists ref.deid_map (patient_id varchar, study_id varchar);
create or replace procedure ref.add_study_ids() returns varchar language sql as
$$
begin
  insert into ref.deid_map select patient_id, uuid_string() from silver.patient_t p
  where not exists (select 1 from ref.deid_map m where m.patient_id = p.patient_id);
  return 'Done';
end;
$$;
call ref.add_study_ids();

-- SECURE hides the definition and stops the optimizer from leaking underlying rows.
create or replace secure view deid.discharge as
select m.study_id,
       iff(a.age >= 90, '90+', a.age::varchar) as age,
       p.sex,
       year(d.discharge_date) as discharge_year,
       d.los_days, s.ed_visits, s.comorbidity_raw as comorbidity_points, s.lace_total, s.risk_tier,
       exists (select 1 from silver.sdoh_t x where x.patient_id = d.patient_id) as has_social_need,
       (select count(*) from gold.care_gap_t g where g.encounter_id = d.encounter_id and g.severity = 'GAP') as care_gaps
from gold.index_discharge_t d
join gold.lace_score_t s on s.encounter_id = d.encounter_id
join silver.patient_t p on p.patient_id = d.patient_id
join ref.deid_map m on m.patient_id = d.patient_id
join (select patient_id, floor(months_between(current_date(), birth_date) / 12)::int as age from silver.patient_t) a on a.patient_id = d.patient_id;

create role if not exists DEID_ANALYST;
grant usage on warehouse READMIT_WH to role DEID_ANALYST;
grant usage on database READMIT to role DEID_ANALYST;
grant usage on schema READMIT.DEID to role DEID_ANALYST;
grant select on view READMIT.DEID.DISCHARGE to role DEID_ANALYST;
grant role DEID_ANALYST to role SYSADMIN;

-- Prove the boundary: the first query works, the others must fail.
-- use role DEID_ANALYST; use secondary roles none; select * from READMIT.DEID.DISCHARGE limit 10;
-- select count(*) from READMIT.SHARE.PATIENT;
-- select count(*) from READMIT.REF.DEID_MAP;

-- 06  The four views Data 360 may read. Nothing else in the database is visible to it.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

-- People being worked, heart failure inpatients about to go home, and clinic registrations to match against.
create or replace view share.patient as
select p.patient_id, p.patient_key, p.mrn, p.facility, p.family_name, p.given_name,
       p.birth_date, p.language, p.phone, p.loaded_at as updated_at
from silver.patient_t p
where p.facility = 'CLINIC'
   or p.patient_id in (select patient_id from gold.eligible_discharge_t)
   or p.patient_id in (select patient_id from silver.encounter_t where enc_class = 'IMP' and status = 'in-progress' and reason_code like 'I50%');

create or replace view share.worklist as
select w.encounter_id, w.patient_id, p.patient_key, w.discharge_date, w.contact_due_date, w.priority,
       w.lace_total, w.risk_tier, w.red_flag_count, w.care_gap_count, w.loaded_at as updated_at
from gold.worklist_t w join silver.patient_t p on p.patient_id = w.patient_id;

create or replace view share.care_gap as
select g.care_gap_id, g.encounter_id, p.patient_key, g.rule_id, g.rule_version, g.severity, g.title, g.detail, g.basis
from gold.care_gap_t g join silver.patient_t p on p.patient_id = g.patient_id;

create or replace view share.fact as
select f.fact_id, p.patient_key, f.source_type, f.fact_date, f.fact_text
from gold.fact_t f join silver.patient_t p on p.patient_id = f.patient_id;

grant select on all views in schema READMIT.SHARE to role DATA360_READER;
grant select on future views in schema READMIT.SHARE to role DATA360_READER;

-- Prove the boundary: the first query works, the second must fail.
-- Without "secondary roles none" your own admin rights also apply and the second query succeeds.
-- use role DATA360_READER; use secondary roles none; select count(*) from READMIT.SHARE.WORKLIST;
-- select count(*) from READMIT.SILVER.PATIENT;

-- ---------------------------------------------------------------------------------------------
-- Connect Data 360 without keys. In Data Cloud Setup > Other Connectors > New > Snowflake,
-- choose "Identity Provider Based", copy the external ID, and KEEP THAT FORM OPEN.
-- Replace the three placeholders, run this, then finish the connection with user DATA360_SVC.
-- ---------------------------------------------------------------------------------------------
-- use role accountadmin;
-- create or replace user DATA360_SVC
--   type = service
--   workload_identity = (
--     type = oidc
--     issuer = 'https://YOUR-DOMAIN.my.salesforce.com/services/connectors'
--     subject = 'PASTE-EXTERNAL-ID'
--     oidc_audience_list = ('https://YOUR-DOMAIN.my.salesforce.com'))
--   default_role = DATA360_READER
--   default_warehouse = READMIT_WH;
-- grant role DATA360_READER to user DATA360_SVC;

-- 12  Who read patient data, what, when and why.
-- Snowflake writes ACCESS_HISTORY itself. No customer role can change or delete it. It keeps 365 days and can lag by up to 3 hours.
-- HIPAA asks for six years of documentation, so production must also export it to write-once storage.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;
create schema if not exists AUDIT;

-- Every role that may touch patient data needs a stated purpose.
create or replace table audit.role_purpose (role_name varchar, purpose varchar);
insert into audit.role_purpose values
 ('DATA360_READER','Treatment: care coordination in Salesforce'),
 ('AGENT_TOOL_CALLER','Treatment: score explanation (unused)'),
 ('DEID_ANALYST','Analysis: de-identified data only'),
 ('ACCOUNTADMIN','Build and test, synthetic data only');

create or replace view audit.data_access as
select h.query_start_time as accessed_at, h.user_name, q.role_name,
       coalesce(r.purpose, 'NO STATED PURPOSE: review') as purpose,
       o.value:objectName::varchar as object_name,
       split_part(o.value:objectName::varchar,'.',2) in ('SEED','BRONZE','SILVER','GOLD','SHARE') as has_phi,
       q.query_type, h.query_id
from snowflake.account_usage.access_history h
join snowflake.account_usage.query_history q on q.query_id = h.query_id
left join audit.role_purpose r on r.role_name = q.role_name
, lateral flatten(input => h.direct_objects_accessed) o
where startswith(o.value:objectName::varchar, 'READMIT.');

create role if not exists PHI_AUDITOR;
grant usage on warehouse READMIT_WH to role PHI_AUDITOR;
grant usage on database READMIT to role PHI_AUDITOR;
grant usage on schema READMIT.AUDIT to role PHI_AUDITOR;
grant select on view READMIT.AUDIT.DATA_ACCESS to role PHI_AUDITOR;
grant role PHI_AUDITOR to role SYSADMIN;

-- Who has read patient data this week, and why?
select accessed_at::date as day, user_name, role_name, purpose, object_name, count(*) as reads
from audit.data_access
where has_phi and accessed_at > dateadd('day', -7, current_timestamp())
group by all order by day desc, reads desc;

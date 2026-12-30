-- 09  Live demo: Samuel Reed (P011) goes home. Run one block at a time.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

-- 1. Before: he is still an inpatient, so this returns no rows.
select * from share.worklist where patient_id = 'P011';

-- 2. The discharge arrives as a new version of his Encounter. The old version is kept.
insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select resource_type, resource_id, source_system,
       object_insert(object_insert(object_insert(raw::object, 'status', 'finished', true),
         'period', object_insert(raw:period::object, 'end', to_char(current_date(),'YYYY-MM-DD'), true), true),
         'hospitalization', object_construct('dischargeDisposition', object_construct('coding', array_construct(object_construct('code','home')))), true)::variant
from silver.latest_resource
where resource_type = 'Encounter' and resource_id = 'E011' and raw:status::varchar = 'in-progress';
call gold.refresh_tables();

-- 3. After: one row, LACE 14, HIGH, five care gaps. Now run the Flow in Salesforce.
select * from share.worklist where patient_id = 'P011';
select rule_id, detail from share.care_gap where encounter_id = 'E011' order by care_gap_id;

-- 4. What if the discharge is cancelled? Another version arrives and he drops off the list.
insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select resource_type, resource_id, source_system,
       object_insert(object_insert(raw::object, 'status', 'in-progress', true),
         'period', object_delete(raw:period::object, 'end'), true)::variant
from silver.latest_resource
where resource_type = 'Encounter' and resource_id = 'E011' and raw:status::varchar = 'finished';
call gold.refresh_tables();

-- 5. Reset for the next rehearsal: keep only the first version. Also reject any draft saved for him in Salesforce.
delete from bronze.fhir_resource
where resource_type = 'Encounter' and resource_id = 'E011'
  and loaded_at > (select min(loaded_at) from bronze.fhir_resource where resource_type = 'Encounter' and resource_id = 'E011');
call gold.refresh_tables();

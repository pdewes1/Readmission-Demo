-- 09  Live demo: Samuel Reed (P011) goes home. Run 10 first. Run one block at a time.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

-- 1. Before: he is still an inpatient, so this returns no rows.
select * from share.worklist where patient_id = 'P011';

-- 2. The hospital sends an HL7 v2 discharge message (ADT^A03). It is checked, turned into FHIR and scored.
insert into bronze.hl7_message (raw)
select bronze.sample_adt('A03', 'DEMO-' || uuid_string(), 'MRN-1011', '19460611', 'E011', null, to_char(current_date(),'YYYYMMDD'));
call bronze.process_adt();
call gold.refresh_tables();

-- 3. After: one row, LACE 14, HIGH, five care gaps. Now run the alert Flow in Salesforce.
select * from share.worklist where patient_id = 'P011';
select rule_id, detail from share.care_gap where encounter_id = 'E011' order by care_gap_id;

-- 4. What if the discharge is cancelled? The hospital sends ADT^A13 and he drops off the list.
insert into bronze.hl7_message (raw)
select bronze.sample_adt('A13', 'DEMO-' || uuid_string(), 'MRN-1011', '19460611', 'E011', null, null);
call bronze.process_adt();
call gold.refresh_tables();

-- 5. Reset for the next rehearsal: keep only the first version. Also delete any alert or draft saved for him in Salesforce.
delete from bronze.fhir_resource where resource_type = 'Encounter' and resource_id = 'E011' and source_system = 'ADT';
delete from bronze.hl7_message where startswith(bronze.hl7_field(raw,'MSH',10), 'DEMO-');
call gold.refresh_tables();

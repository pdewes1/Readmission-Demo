-- 04  Typed views over the raw JSON, plus a saved table (_t) of each. The views hold the logic; readers use the tables.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

-- One random salt, created once. The patient key cannot be reversed without it.
-- A keyed record is pseudonymized, not de-identified: it is still PHI.
create table if not exists ref.key_salt (salt varchar);
insert into ref.key_salt select uuid_string() where not exists (select 1 from ref.key_salt);

create or replace view silver.latest_resource as
select resource_type, resource_id, source_system, raw, loaded_at
from bronze.fhir_resource
-- Records a hospital marks as entered in error, and cancelled visits, count for nothing. The newest version decides.
qualify row_number() over (partition by resource_type, resource_id order by loaded_at desc) = 1
    and coalesce(raw:status::varchar, '') <> 'entered-in-error'
    and not (resource_type = 'Encounter' and coalesce(raw:status::varchar, '') = 'cancelled');

create or replace view silver.patient as
select resource_id as patient_id,
       left(sha2((select max(salt) from ref.key_salt) || resource_id, 256), 24) as patient_key,
       raw:identifier[0]:value::varchar as mrn,
       source_system as facility,
       raw:name[0]:family::varchar as family_name,
       raw:name[0]:given[0]::varchar as given_name,
       raw:birthDate::date as birth_date,
       raw:gender::varchar as sex,
       raw:communication[0]:language:coding[0]:code::varchar as language,
       raw:telecom[0]:value::varchar as phone,
       loaded_at
from silver.latest_resource where resource_type = 'Patient';

create or replace view silver.encounter as
select resource_id as encounter_id,
       split_part(raw:subject:reference::varchar,'/',2) as patient_id,
       raw:class:code::varchar as enc_class,
       raw:status::varchar as status,
       raw:priority:coding[0]:code::varchar = 'EM' as is_emergent,
       raw:period:start::date as admit_date,
       raw:period:end::date as discharge_date,
       raw:hospitalization:dischargeDisposition:coding[0]:code::varchar as disposition,
       raw:reasonCode[0]:coding[0]:code::varchar as reason_code,
       loaded_at
from silver.latest_resource where resource_type = 'Encounter';

create or replace view silver.condition_dx as
select resource_id as condition_id,
       split_part(raw:subject:reference::varchar,'/',2) as patient_id,
       raw:code:coding[0]:code::varchar as code,
       loaded_at
from silver.latest_resource
where resource_type = 'Condition' and raw:clinicalStatus:coding[0]:code::varchar = 'active'
  and not startswith(raw:code:coding[0]:code::varchar, 'Z');   -- social needs are read separately

create or replace view silver.sdoh as
select resource_id as sdoh_id,
       split_part(raw:subject:reference::varchar,'/',2) as patient_id,
       raw:code:coding[0]:code::varchar as code,
       raw:code:text::varchar as label,
       raw:recordedDate::date as recorded_date,
       loaded_at
from silver.latest_resource
where resource_type = 'Condition' and raw:clinicalStatus:coding[0]:code::varchar = 'active'
  and startswith(raw:code:coding[0]:code::varchar, 'Z');

create or replace view silver.claim as
select resource_id as claim_id,
       split_part(raw:patient:reference::varchar,'/',2) as patient_id,
       raw:type:coding[0]:code::varchar as claim_type,
       raw:subType:coding[0]:code::varchar as sub_type,
       raw:provider:display::varchar as provider,
       coalesce(raw:item[0]:productOrService:coding[0]:code, raw:diagnosis[0]:diagnosisCodeableConcept:coding[0]:code)::varchar as code,
       raw:item[0]:productOrService:text::varchar as item_name,
       raw:billablePeriod:start::date as service_date,
       raw:payment:amount:value::number(10,2) as paid,
       loaded_at
from silver.latest_resource where resource_type = 'ExplanationOfBenefit' and raw:status::varchar = 'active';

create or replace view silver.note as
select resource_id as note_id,
       split_part(raw:subject:reference::varchar,'/',2) as patient_id,
       left(raw:date::varchar, 10)::date as note_date,
       base64_decode_string(raw:content[0]:attachment:data::varchar) as note_text,
       loaded_at
from silver.latest_resource where resource_type = 'DocumentReference';

create or replace view silver.medication as
select resource_id as med_id,
       split_part(raw:subject:reference::varchar,'/',2) as patient_id,
       raw:medicationCodeableConcept:coding[0]:code::varchar as rxcui,
       raw:medicationCodeableConcept:text::varchar as drug_name,
       raw:status::varchar as status,
       coalesce(raw:doNotPerform::boolean, false) as do_not_perform,
       raw:reasonCode[0]:text::varchar as reason_text,
       raw:authoredOn::date as start_date,
       loaded_at
from silver.latest_resource where resource_type = 'MedicationRequest';

create or replace view silver.observation as
select resource_id as obs_id,
       split_part(raw:subject:reference::varchar,'/',2) as patient_id,
       raw:code:coding[0]:code::varchar as loinc,
       raw:code:text::varchar as obs_name,
       -- Pounds become kilograms here, so every rule compares like with like.
       iff(raw:valueQuantity:unit::varchar in ('lb','lbs','[lb_av]'), raw:valueQuantity:value::float * 0.45359237, raw:valueQuantity:value::float)::number(10,1) as obs_value,
       iff(raw:valueQuantity:unit::varchar in ('lb','lbs','[lb_av]'), 'kg', raw:valueQuantity:unit::varchar) as unit,
       raw:effectiveDateTime::date as obs_date,
       loaded_at
from silver.latest_resource where resource_type = 'Observation';

create or replace view silver.appointment as
select resource_id as appointment_id,
       split_part(raw:participant[0]:actor:reference::varchar,'/',2) as patient_id,
       raw:status::varchar as status,
       left(raw:start::varchar, 10)::date as appt_date,
       loaded_at
from silver.latest_resource where resource_type = 'Appointment';

create or replace view silver.procedure_done as
select resource_id as procedure_id,
       split_part(raw:subject:reference::varchar,'/',2) as patient_id,
       raw:code:coding[0]:code::varchar as code,
       raw:performedDateTime::date as done_date,
       loaded_at
from silver.latest_resource where resource_type = 'Procedure';

-- Saved copies. Without them Snowflake re-plans every nested view on each read, which took about 30 seconds.
create or replace table silver.patient_t as select * from silver.patient;
create or replace table silver.encounter_t as select * from silver.encounter;
create or replace table silver.condition_dx_t as select * from silver.condition_dx;
create or replace table silver.medication_t as select * from silver.medication;
create or replace table silver.observation_t as select * from silver.observation;
create or replace table silver.appointment_t as select * from silver.appointment;
create or replace table silver.procedure_done_t as select * from silver.procedure_done;

create or replace table silver.sdoh_t as select * from silver.sdoh;
create or replace table silver.claim_t as select * from silver.claim;
create or replace table silver.note_t as select * from silver.note;

-- 03  Turns the sample rows into FHIR R4 JSON and lands them raw, as an integration engine would.
-- Append only: a change arrives as a new version, and SILVER reads the latest one.
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

create or replace table bronze.fhir_resource (
  resource_type varchar not null, resource_id varchar not null, source_system varchar not null,
  raw variant not null, loaded_at timestamp_ltz not null default current_timestamp());

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'Patient', patient_id, facility, object_construct(
  'resourceType','Patient','id',patient_id,
  'identifier', array_construct(object_construct('type',object_construct('coding',array_construct(object_construct('code','MR'))),'system','urn:facility:'||facility,'value',mrn)),
  'name', array_construct(object_construct('family',family_name,'given',array_construct(given_name))),
  'birthDate', to_char(birth_date,'YYYY-MM-DD'), 'gender', sex,
  'telecom', array_construct(object_construct('system','phone','value',phone)),
  'communication', array_construct(object_construct('language',object_construct('coding',array_construct(object_construct('code',language))),'preferred',true)))
from seed.patient;

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'Encounter', encounter_id, 'HOSPITAL', object_construct(
  'resourceType','Encounter','id',encounter_id,'status',status,
  'class', object_construct('system','http://terminology.hl7.org/CodeSystem/v3-ActCode','code',enc_class),
  'priority', object_construct('coding',array_construct(object_construct('code',iff(is_emergent,'EM','EL')))),
  'subject', object_construct('reference','Patient/'||patient_id),
  'period', object_construct('start',to_char(dateadd('day',-admit_ago,current_date()),'YYYY-MM-DD'),
                             'end',to_char(dateadd('day',-discharge_ago,current_date()),'YYYY-MM-DD')),
  'reasonCode', array_construct(object_construct('coding',array_construct(object_construct('system','http://hl7.org/fhir/sid/icd-10-cm','code',reason_code)))),
  'hospitalization', object_construct('dischargeDisposition',object_construct('coding',array_construct(object_construct('code',disposition)))))
from seed.encounter;

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'Condition', condition_id, 'HOSPITAL', object_construct(
  'resourceType','Condition','id',condition_id,
  'clinicalStatus', object_construct('coding',array_construct(object_construct('code','active'))),
  'code', object_construct('coding',array_construct(object_construct('system','http://hl7.org/fhir/sid/icd-10-cm','code',code))),
  'subject', object_construct('reference','Patient/'||patient_id))
from seed.condition_dx;

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'MedicationRequest', med_id, 'HOSPITAL', object_construct(
  'resourceType','MedicationRequest','id',med_id,'status',status,'intent','order','doNotPerform',do_not_perform,
  'medicationCodeableConcept', object_construct('text',drug_name,'coding',array_construct(object_construct('system','http://www.nlm.nih.gov/research/umls/rxnorm','code',rxcui))),
  'reasonCode', iff(reason_text is null, null, array_construct(object_construct('text',reason_text))),
  'subject', object_construct('reference','Patient/'||patient_id),
  'authoredOn', to_char(dateadd('day',-start_ago,current_date()),'YYYY-MM-DD'))
from seed.medication;

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'Observation', obs_id, 'HOSPITAL', object_construct(
  'resourceType','Observation','id',obs_id,'status','final',
  'code', object_construct('text',obs_name,'coding',array_construct(object_construct('system','http://loinc.org','code',loinc))),
  'subject', object_construct('reference','Patient/'||patient_id),
  'effectiveDateTime', to_char(dateadd('day',-obs_ago,current_date()),'YYYY-MM-DD'),
  'valueQuantity', object_construct('value',obs_value,'unit',unit))
from seed.observation;

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'Appointment', appointment_id, 'HOSPITAL', object_construct(
  'resourceType','Appointment','id',appointment_id,'status',status,
  'start', to_char(dateadd('day',-appt_ago,current_date()),'YYYY-MM-DD')||'T09:00:00Z',
  'end', to_char(dateadd('day',-appt_ago,current_date()),'YYYY-MM-DD')||'T09:30:00Z',
  'participant', array_construct(object_construct('actor',object_construct('reference','Patient/'||patient_id),'status','accepted')))
from seed.appointment;

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'Procedure', procedure_id, 'HOSPITAL', object_construct(
  'resourceType','Procedure','id',procedure_id,'status','completed',
  'code', object_construct('coding',array_construct(object_construct('system','http://snomed.info/sct','code',code))),
  'subject', object_construct('reference','Patient/'||patient_id),
  'performedDateTime', to_char(dateadd('day',-done_ago,current_date()),'YYYY-MM-DD'))
from seed.procedure_done;


insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'ExplanationOfBenefit', claim_id, 'PAYER', object_construct(
  'resourceType','ExplanationOfBenefit','id',claim_id,'status','active','use','claim','outcome','complete',
  'type', object_construct('coding',array_construct(object_construct('system','http://terminology.hl7.org/CodeSystem/claim-type','code',claim_type))),
  'subType', iff(sub_type is null, null, object_construct('coding',array_construct(object_construct('code',sub_type)))),
  'patient', object_construct('reference','Patient/'||patient_id),
  'billablePeriod', object_construct('start',to_char(dateadd('day',-service_ago,current_date()),'YYYY-MM-DD')),
  'created', to_char(dateadd('day',-service_ago,current_date()),'YYYY-MM-DD'),
  'insurer', object_construct('display','Sample Health Plan'),
  'insurance', array_construct(object_construct('focal',true,'coverage',object_construct('display','Sample Health Plan'))),
  'provider', object_construct('display',provider),
  'diagnosis', iff(claim_type = 'pharmacy', null, array_construct(object_construct('sequence',1,'diagnosisCodeableConcept',object_construct('coding',array_construct(object_construct('system','http://hl7.org/fhir/sid/icd-10-cm','code',code)))))),
  'item', iff(claim_type = 'pharmacy', array_construct(object_construct('sequence',1,'productOrService',object_construct('text',item_name,'coding',array_construct(object_construct('system','http://www.nlm.nih.gov/research/umls/rxnorm','code',code))))), null),
  'payment', object_construct('amount',object_construct('value',paid,'currency','USD')))
from seed.claim;

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'Condition', sdoh_id, 'HOSPITAL', object_construct(
  'resourceType','Condition','id',sdoh_id,
  'clinicalStatus', object_construct('coding',array_construct(object_construct('code','active'))),
  'category', array_construct(object_construct('coding',array_construct(object_construct('system','http://hl7.org/fhir/us/sdoh-clinicalcare/CodeSystem/SDOHCC-CodeSystemTemporaryCodes','code','sdoh-category-unspecified')))),
  'code', object_construct('text',label,'coding',array_construct(object_construct('system','http://hl7.org/fhir/sid/icd-10-cm','code',code))),
  'subject', object_construct('reference','Patient/'||patient_id),
  'recordedDate', to_char(dateadd('day',-recorded_ago,current_date()),'YYYY-MM-DD'))
from seed.sdoh;

insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
select 'DocumentReference', note_id, 'HOSPITAL', object_construct(
  'resourceType','DocumentReference','id',note_id,'status','current',
  'type', object_construct('text','Telephone note'),
  'subject', object_construct('reference','Patient/'||patient_id),
  'date', to_char(dateadd('day',-note_ago,current_date()),'YYYY-MM-DD')||'T15:00:00Z',
  'content', array_construct(object_construct('attachment',object_construct('contentType','text/plain','data',base64_encode(note_text)))))
from seed.note;

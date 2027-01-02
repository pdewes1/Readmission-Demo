-- 10  ADT feed: HL7 v2 messages land raw, are checked, then become FHIR Encounter versions.
-- Stands in for the integration engine. Handles A01 (admit), A03 (discharge) and A13 (cancel discharge).
use role accountadmin; use database READMIT; use warehouse READMIT_WH;

create table if not exists bronze.hl7_message (
  message_seq int autoincrement start 1 increment 1 order, raw varchar not null, received_at timestamp_ltz not null default current_timestamp(),
  status varchar not null default 'NEW', status_reason varchar);

-- Field n of a segment, numbered as HL7 does.
create or replace function bronze.hl7_field(raw varchar, segment varchar, n float) returns varchar language javascript as
$$
const line = (RAW || '').split(/\r\n|\r|\n/).find(l => l.startsWith(SEGMENT + '|'));
if (!line) return null;
const fields = line.split('|');
const value = fields[SEGMENT === 'MSH' ? N - 1 : N];   // MSH-1 is the separator itself
return value === undefined || value === '' ? null : value;
$$;

create or replace view bronze.adt_message as
select message_seq, status, status_reason, received_at,
       split_part(bronze.hl7_field(raw,'MSH',9),'^',2) as event,
       bronze.hl7_field(raw,'MSH',10) as control_id,
       split_part(bronze.hl7_field(raw,'PID',3),'^',1) as mrn,
       try_to_date(bronze.hl7_field(raw,'PID',7),'YYYYMMDD') as birth_date,
       split_part(bronze.hl7_field(raw,'PV1',19),'^',1) as visit_id,
       bronze.hl7_field(raw,'PV1',2) as patient_class,
       bronze.hl7_field(raw,'PV1',4) as admission_type,
       bronze.hl7_field(raw,'PV1',36) as disposition_code,
       try_to_date(left(bronze.hl7_field(raw,'PV1',44),8),'YYYYMMDD') as admit_date,
       try_to_date(left(bronze.hl7_field(raw,'PV1',45),8),'YYYYMMDD') as discharge_date,
       split_part(bronze.hl7_field(raw,'DG1',3),'^',1) as diagnosis
from bronze.hl7_message;

-- Applies new messages in order. Anything that does not match exactly is rejected with a reason, never guessed.
create or replace procedure bronze.process_adt() returns varchar language sql as
$$
declare
  applied int default 0;
  refused int default 0;
  seq int;
  why varchar;
  waiting cursor for select message_seq from bronze.hl7_message where status = 'NEW' order by message_seq;
begin
  for m in waiting do
    seq := m.message_seq;
    why := (select case
             when a.event is null or a.control_id is null then 'Not a readable ADT message'
             when a.event not in ('A01','A03','A13') then 'Event not handled: ' || a.event
             when (select count(*) from bronze.adt_message x where x.control_id = a.control_id and x.status = 'APPLIED') > 0 then 'Duplicate control ID'
             when p.patient_id is null then 'Record number and birth date do not match one patient'
             when a.visit_id is null then 'No visit number'
             when a.event = 'A01' and e.resource_id is not null then 'Visit already exists'
             when a.event = 'A01' and a.admit_date is null then 'No admit date'
             when a.event <> 'A01' and e.resource_id is null then 'Visit not found'
             when a.event <> 'A01' and e.raw:subject:reference::varchar <> 'Patient/' || p.patient_id then 'Visit belongs to another patient'
             when a.event = 'A03' and e.raw:status::varchar <> 'in-progress' then 'Visit is not open'
             when a.event = 'A03' and a.discharge_date is null then 'No discharge date'
             when a.event = 'A03' and a.discharge_date < e.raw:period:start::date then 'Discharge is before admission'
             when a.event = 'A03' and a.discharge_date > current_date() then 'Discharge date is in the future'
             when a.event = 'A01' and a.admit_date > current_date() then 'Admit date is in the future'
             when a.event = 'A13' and e.raw:status::varchar <> 'finished' then 'Visit is not closed'
             else '' end
      from bronze.adt_message a
      left join silver.patient p on p.mrn = a.mrn and p.birth_date = a.birth_date and p.facility = 'HOSPITAL'
      left join silver.latest_resource e on e.resource_type = 'Encounter' and e.resource_id = a.visit_id
      where a.message_seq = :seq);
    if (why = '') then
      insert into bronze.fhir_resource (resource_type, resource_id, source_system, raw)
      select 'Encounter', a.visit_id, 'ADT',
             case a.event
               when 'A03' then object_insert(object_insert(object_insert(e.raw::object, 'status', 'finished', true),
                 'period', object_insert(e.raw:period::object, 'end', to_char(a.discharge_date,'YYYY-MM-DD'), true), true),
                 'hospitalization', object_construct('dischargeDisposition', object_construct('coding', array_construct(object_construct('code',
                   case when a.disposition_code = '01' then 'home' when a.disposition_code in ('50','51') then 'hosp'
                        when a.disposition_code = '20' then 'exp' else 'oth' end)))), true)
               when 'A13' then object_insert(object_insert(e.raw::object, 'status', 'in-progress', true),
                 'period', object_delete(e.raw:period::object, 'end'), true)
               else object_construct('resourceType','Encounter','id',a.visit_id,'status','in-progress',
                 'class', object_construct('system','http://terminology.hl7.org/CodeSystem/v3-ActCode','code',
                   case a.patient_class when 'I' then 'IMP' when 'E' then 'EMER' else 'AMB' end),
                 'priority', object_construct('coding',array_construct(object_construct('code',iff(a.admission_type = 'E','EM','EL')))),
                 'subject', object_construct('reference','Patient/'||p.patient_id),
                 'period', object_construct('start',to_char(a.admit_date,'YYYY-MM-DD')),
                 'reasonCode', array_construct(object_construct('coding',array_construct(object_construct('system','http://hl7.org/fhir/sid/icd-10-cm','code',a.diagnosis)))))
             end::variant
      from bronze.adt_message a
      join silver.patient p on p.mrn = a.mrn and p.birth_date = a.birth_date and p.facility = 'HOSPITAL'
      left join silver.latest_resource e on e.resource_type = 'Encounter' and e.resource_id = a.visit_id
      where a.message_seq = :seq;
      update bronze.hl7_message set status = 'APPLIED' where message_seq = :seq;
      applied := applied + 1;
    else
      update bronze.hl7_message set status = 'REJECTED', status_reason = :why where message_seq = :seq;
      refused := refused + 1;
    end if;
  end for;
  return applied || ' applied, ' || refused || ' rejected';
end;
$$;

-- Builds a test message. A real feed would send these.
create or replace function bronze.sample_adt(event varchar, control_id varchar, mrn varchar, birth varchar, visit varchar, admit varchar, discharge varchar)
returns varchar language javascript as
$$
const pv1 = new Array(46).fill('');
pv1[0] = 'PV1'; pv1[1] = '1'; pv1[2] = 'I'; pv1[3] = '4N^410^1'; pv1[4] = 'E'; pv1[19] = VISIT; pv1[44] = ADMIT || '';
if (EVENT === 'A03') { pv1[36] = '01'; pv1[45] = DISCHARGE || ''; }
return ['MSH|^~\\&|ADT|HOSPITAL|READMIT|READMIT|||ADT^' + EVENT + '|' + CONTROL_ID + '|P|2.5.1',
        'PID|1||' + MRN + '^^^HOSPITAL^MR||||' + BIRTH, pv1.join('|'), 'DG1|1||I50.23^^I10'].join('\r');
$$;

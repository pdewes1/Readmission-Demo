// Builds edge.sql: 42 patients on the exact boundary of each rule and 26 HL7 messages, most of them bad.
// It loads them, scores them, copies the results out, removes them, and proves the shared views are unchanged.
// Run: node edge.js, paste edge.sql into Snowflake, run all, save the OUT cell as out.txt, then node rescore.js out.txt
const NOW=Date.parse(new Date().toLocaleDateString('en-CA',{timeZone:'America/Chicago'}));   // the Snowflake account runs on Chicago time
const day=n=>{const d=new Date(NOW-n*864e5);return d.toISOString().slice(0,10)};
const R=[],X=[];let k=0;const cc=(system,code)=>({coding:[{system,code}]});
const put=(t,id,src,o)=>R.push([t,id,src,JSON.stringify({resourceType:t,id,...o})]);
const RX={RAAS:'29046',BB:'20352',MRA:'9997',SGLT2:'1545653',LOOP:'4603'};
function P(name,o,exp){const n=String(++k).padStart(2,'0'),p='T'+n,ref={reference:'Patient/'+p};o={d:3,los:5,em:true,disp:'home',ef:55,w:[[0,80],[-1,80]],fu:[['booked',-5]],mr:-1,meds:[['LOOP','active']],ed:[],claims:[],dx:['I50.23'],...o};
 put('Patient',p,'HOSPITAL',{identifier:[{type:{coding:[{code:'MR'}]},system:'urn:facility:HOSPITAL',value:'MRN-T'+n}],name:[{family:'Test'+n,given:['Edge']}],birthDate:'1950-01-'+n.slice(0,2).replace(/^(3[2-9]|4\d)$/,'15'),gender:'female',telecom:[{system:'phone',value:'312-555-09'+n}]});
 const enc=(id,c,st,em,a,d,rc,disp)=>put('Encounter',id,'HOSPITAL',{status:st,class:{code:c},priority:{coding:[{code:em?'EM':'EL'}]},subject:ref,period:{start:day(a),...(d===null?{}:{end:day(d)})},reasonCode:[cc('http://hl7.org/fhir/sid/icd-10-cm',rc)],...(disp?{hospitalization:{dischargeDisposition:{coding:[{code:disp}]}}}:{})});
 const D=o.d;if(o.open)enc('ET'+n,'IMP','in-progress',true,2,null,'I50.23');else enc('ET'+n,'IMP','finished',o.em,D+o.los,D,o.reason||'I50.23',o.disp);
 (o.more||[]).forEach((m,i)=>enc('ET'+n+'x'+i,...m));
 o.dx.forEach((c,i)=>put('Condition','CT'+n+i,'HOSPITAL',{clinicalStatus:{coding:[{code:'active'}]},code:cc('icd',c),subject:ref}));
 o.meds.forEach(([c,st,no,why],i)=>put('MedicationRequest','MT'+n+i,'HOSPITAL',{status:st,intent:'order',doNotPerform:!!no,medicationCodeableConcept:{text:c.toLowerCase()+' test',...cc('rx',RX[c])},...(why?{reasonCode:[{text:why}]}:{}),subject:ref,authoredOn:day(D)}));
 const ob=(id,l,t,v,u,a,st)=>put('Observation',id,'HOSPITAL',{status:st||'final',code:{text:t,...cc('http://loinc.org',l)},subject:ref,effectiveDateTime:day(a),valueQuantity:{value:v,unit:u}});
 if(o.ef!==null)ob('OT'+n+'e','10230-1','Ejection fraction',o.ef,'%',D+1,o.efst);
 o.w.forEach(([rel,v,u],i)=>ob('OT'+n+'w'+i,'29463-7','Body weight',v,u||'kg',D+rel));
 o.fu.forEach(([st,rel],i)=>put('Appointment','AT'+n+i,'HOSPITAL',{status:st,start:day(D+rel)+'T09:00:00Z',participant:[{actor:ref,status:'accepted'}]}));
 if(o.mr!==null)put('Procedure','PT'+n,'HOSPITAL',{status:'completed',code:cc('sct','430193006'),subject:ref,performedDateTime:day(D+o.mr)});
 const adm=D+o.los;o.ed.forEach(([b,st],i)=>put('Encounter','VT'+n+i,'HOSPITAL',{status:st||'finished',class:{code:'EMER'},priority:{coding:[{code:'EM'}]},subject:ref,period:{start:day(adm+b),end:day(adm+b)},reasonCode:[cc('icd','R06.02')]}));
 o.claims.forEach((b,i)=>put('ExplanationOfBenefit','KT'+n+i,'PAYER',{status:'active',type:{coding:[{code:'institutional'}]},subType:{coding:[{code:'emergency'}]},patient:ref,billablePeriod:{start:day(adm+b)},provider:{display:'Test Hospital'},diagnosis:[{diagnosisCodeableConcept:cc('icd','R06.02')}]}));
 X.push({p,name,exp});}
// exp: [LACE or null when unlisted, gaps]. Baseline: los 5=4, emergency 3, heart failure 2 = 9
P('ejection fraction 40, no heart failure medicines',{ef:40},[9,'GAP-GDMT-BB,GAP-GDMT-MRA,GAP-GDMT-RAAS,GAP-GDMT-SGLT2']);
P('ejection fraction 41',{ef:41},[9,'']);
P('weight up exactly 2.3 kg',{w:[[0,80],[-2,82.3]]},[9,'RED-WEIGHT']);
P('weight up 2.2 kg',{w:[[0,80],[-2,82.2]]},[9,'']);
P('weight up 3 kg on day 8',{d:10,w:[[0,80],[-2,80],[-8,83]]},[9,'']);
P('weight recorded in pounds after kilograms',{w:[[0,80],[-2,176,'lb']]},[9,'']);
P('follow-up on day 7',{fu:[['booked',-7]]},[9,'']);
P('follow-up on day 8',{fu:[['booked',-8]]},[9,'GAP-FU7']);
P('follow-up cancelled',{fu:[['cancelled',-5]]},[9,'GAP-FU7']);
P('follow-up missed by patient',{d:6,fu:[['noshow',-4]]},[9,'GAP-FU7']);
P('discharged 30 days ago',{d:30},[9,'']);
P('discharged 31 days ago',{d:31},[null,'']);
P('died in hospital',{disp:'exp'},[null,'']);
P('discharged to hospice',{disp:'hosp'},[null,'']);
P('already back in hospital',{more:[['IMP','in-progress',true,1,null,'I50.23']]},[null,'']);
P('same-day stay',{los:0},[5,'']);
P('3-day stay',{los:3},[8,'']);
P('4-day stay',{los:4},[9,'']);
P('6-day stay',{los:6},[9,'']);
P('7-day stay',{los:7},[10,'']);
P('13-day stay',{los:13},[10,'']);
P('14-day stay',{los:14},[12,'']);
P('emergency visit 180 days before',{ed:[[180]]},[10,'']);
P('emergency visit 181 days before',{ed:[[181]]},[9,'']);
P('five emergency visits count as four',{ed:[[10],[20],[30],[40],[50]]},[13,'']);
P('emergency visit on the admission day',{ed:[[0]]},[9,'']);
P('claim one day from a hospital visit',{ed:[[20]],claims:[21]},[10,'']);
P('claim two days from a hospital visit',{ed:[[20]],claims:[22]},[11,'']);
P('planned admission',{em:false},[6,'']);
P('two diabetes codes count once',{dx:['I50.23','E11.9','E11.22']},[12,'']);
P('medicines stopped, no reason',{ef:35,meds:[['LOOP','active'],['RAAS','active'],['BB','stopped'],['MRA','active'],['SGLT2','active']]},[9,'GAP-GDMT-BB']);
P('medicine withheld with a reason',{ef:35,meds:[['LOOP','active'],['RAAS','active'],['BB','active',true,'Slow heart rate'],['MRA','active'],['SGLT2','active']]},[9,'']);
P('medicines checked before discharge only',{mr:1},[9,'GAP-MEDREC']);
P('admitted for pneumonia, not heart failure',{reason:'J18.9'},[null,'']);
P('ejection fraction entered in error',{ef:30,efst:'entered-in-error'},[9,'DATA-EF']);
P('cancelled emergency visit',{ed:[[20,'cancelled']]},[9,'']);
P('two heart failure stays, newest counts',{more:[['IMP','finished',false,40,20,'I50.23','home']]},[9,'']);
P('water tablet on hold',{meds:[['LOOP','on-hold']]},[9,'RED-DIURETIC']);
P('no weight for 2 days',{w:[[0,80]]},[9,'GAP-WEIGHT']);
P('open stay, for a discharge dated before admission',{open:true},[null,'']);
P('open stay, for a discharge dated in the future',{open:true},[null,'']);
P('open stay, for a normal discharge',{open:true},[null,'']);
const H=(ev,cid,mrn,b,v,a,d,disp,sep='\r',dg='DG1|1||I50.23^^I10')=>{const p=Array(46).fill('');p[0]='PV1';p[1]='1';p[2]='I';p[4]='E';p[19]=v||'';p[44]=a||'';p[45]=d||'';p[36]=disp||(ev==='A03'?'01':'');return ['MSH|^~\\&|ADT|HOSPITAL|READMIT|READMIT|||ADT^'+ev+'|'+cid+'|P|2.5.1',...(mrn===null?[]:['PID|1||'+mrn+'^^^HOSPITAL^MR||||'+(b||'')]),p.join('|'),dg].join(sep)};
const d8=n=>day(n).replace(/-/g,''),B='19460611',M='MRN-1011';
const msgs=[
['R','update message (A08)',H('A08','B1',M,B,'E011')],['R','plain text','hello'],['R','blank message',''],
['R','no patient segment',H('A03','B2',null,'','E011','',d8(0))],['R','no birth date',H('A03','B3',M,'','E011','',d8(0))],['R','wrong birth date',H('A03','B4',M,'19460612','E011','',d8(0))],
['R','unknown record number',H('A03','B5','MRN-9999',B,'E011','',d8(0))],['R','another patient\'s visit',H('A03','B6',M,B,'E001','',d8(0))],['R','unknown visit',H('A03','B7',M,B,'E999','',d8(0))],
['R','no visit number',H('A03','B8',M,B,'','',d8(0))],['R','no discharge date',H('A03','B9',M,B,'E011','','')],['R','impossible date, 31 February',H('A03','B10',M,B,'E011','','20270231')],
['R','SQL injection in the record number',H('A03','B11',M+"'; drop table bronze.fhir_resource; --",B,'E011','',d8(0))],['R','cancel for an open stay',H('A13','B12',M,B,'E011')],
['R','admit for a visit that exists',H('A01','B13',M,B,'E011',d8(0))],['R','admit with no date',H('A01','B14',M,B,'EZ1','')],['R','no message ID',H('A03','',M,B,'E011','',d8(0))],
['A','normal discharge, line feeds',H('A03','B15',M,B,'E011','',d8(0),'01','\n')],['R','same message again',H('A03','B15',M,B,'E011','',d8(0))],['R','second discharge, new ID',H('A03','B16',M,B,'E011','',d8(0))],
['A','discharge cancelled',H('A13','B17',M,B,'E011')],['A','discharge, patient died',H('A03','B18',M,B,'E011','',d8(0),'20')],
['R','discharge dated before admission',H('A03','B19','MRN-T40','19500115','ET40','',d8(9))],['R','discharge dated in the future',H('A03','B20','MRN-T41','19500115','ET41','',d8(-10))],
['A','discharge for a test patient',H('A03','B21','MRN-T42','19500115','ET42','',d8(0))],['R','admission dated in the future',H('A01','B22','MRN-T42','19500115','EZ3',d8(-10))]];
const q=s=>"'"+s.replace(/\\/g,'\\\\').replace(/'/g,"''").replace(/\r/g,'\\r').replace(/\n/g,'\\n')+"'";
const pack="select base64_encode(compress(object_construct('raw',(select array_agg(array_construct(resource_type,resource_id,source_system,raw,loaded_at)) from silver.latest_resource),'wl',(select array_agg(object_construct(*)) from gold.worklist_t),'lace',(select array_agg(object_construct(*)) from gold.lace_score_t),'gaps',(select array_agg(care_gap_id) from gold.care_gap_t),'hl7',(select array_agg(array_construct(message_seq,status,status_reason)) within group (order by message_seq) from bronze.hl7_message),'before',(select h from gold.big_before),'deid',(select array_agg(object_construct(*)) from deid.discharge))::varchar,'ZLIB')) as out;";
const hash="select (select hash_agg(*) from share.worklist)||'/'||(select hash_agg(fact_id,fact_text,fact_date) from share.fact)||'/'||(select hash_agg(*) from share.care_gap)||'/'||(select hash_agg(*) from share.patient) as h";
const sql=`use role accountadmin; use database READMIT; use warehouse READMIT_WH; use secondary roles all;
create or replace temporary table gold.big_before as ${hash};
insert into bronze.fhir_resource (resource_type,resource_id,source_system,raw) select column1,column2,column3,parse_json(column4) from values
${R.map(r=>'('+r.map(q).join(',')+')').join(',\n')};
call gold.refresh_tables();
insert into bronze.hl7_message (raw) select column2 from values ${msgs.map((m,i)=>`(${i},${q(m[2])})`).join(',\n')} order by column1;
call bronze.process_adt();
call gold.refresh_tables();
create or replace temporary table gold.big_out as ${pack.replace(/;$/,'')};
delete from bronze.fhir_resource where (source_system='ADT') or (raw:subject:reference::varchar like 'Patient/T__' or raw:patient:reference::varchar like 'Patient/T__' or raw:participant[0]:actor:reference::varchar like 'Patient/T__') or (resource_type='Patient' and resource_id like 'T__');
delete from bronze.hl7_message;
call gold.refresh_tables();
create or replace temporary table gold.big_after as ${hash};
select (select out from gold.big_out) as out, (select h from gold.big_before)=(select h from gold.big_after) as restored;
`;
module.exports={X,msgs,R,NOW};if(require.main===module){require('fs').writeFileSync(__dirname+'/edge.sql',sql);console.log(X.length,'patients',R.length,'resources',msgs.length,'messages',sql.length,'chars')}

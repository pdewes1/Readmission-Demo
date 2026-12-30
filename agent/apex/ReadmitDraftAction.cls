/** Agent action: saves a draft for a nurse to approve. It sends nothing and changes no clinical record. */
public with sharing class ReadmitDraftAction {
    public class Request {
        @InvocableVariable(label='Patient' description='Full name or patient ID, exactly as the user gave it' required=true)
        public String patient;
    }
    public class Response {
        @InvocableVariable(label='Result' description='What was saved')
        public String result;
        @InvocableVariable(label='Draft ID' description='Record ID of the draft')
        public Id draftId;
    }

    @InvocableMethod(label='Save Outreach Draft' description='Saves an outreach draft for a nurse to approve or reject. Sends nothing.')
    public static List<Response> run(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request request : requests) responses.add(save(request.patient)); // An agent sends one request at a time.
        return responses;
    }

    static Response save(String patient) {
        Response response = new Response();
        ReadmitBrief.Output brief;
        try {
            brief = ReadmitBrief.build(patient);
        } catch (ReadmitData.PatientException e) {
            response.result = e.getMessage();
            return response;
        }
        List<Outreach_Draft__c> open = [
            SELECT Id, Name FROM Outreach_Draft__c
            WHERE Patient_Reference__c = :brief.person.reference AND Status__c = 'Draft'
            WITH USER_MODE ORDER BY CreatedDate DESC LIMIT 1];
        if (!open.isEmpty()) {
            response.draftId = open[0].Id;
            response.result = 'A draft is already waiting for review: ' + open[0].Name + '. No new draft was saved.';
            return response;
        }
        List<Patient__c> records = [SELECT Id FROM Patient__c WHERE Id IN :brief.person.crmIds WITH USER_MODE ORDER BY Source_Patient_Id__c LIMIT 1];
        Boolean red = !brief.person.redRules.isEmpty();
        Outreach_Draft__c draft = new Outreach_Draft__c(
            Patient__c = records.isEmpty() ? null : records[0].Id,
            Patient_Reference__c = brief.person.reference,
            Kind__c = red ? 'Clinician review' : 'Outreach call',
            Status__c = 'Draft',
            Evidence_Check__c = brief.evidence,
            Contact_Due__c = brief.person.contactDue,
            Brief__c = brief.text);
        insert as user draft;
        draft = [SELECT Name FROM Outreach_Draft__c WHERE Id = :draft.Id WITH USER_MODE];
        response.draftId = draft.Id;
        response.result = 'Saved ' + draft.Name + ' for ' + brief.person.name + ' as ' +
            (red ? 'a clinician review, because a red flag is open' : 'an outreach call') +
            '. Evidence check: ' + brief.evidence + '. It is waiting for a nurse to approve or reject it. Nothing was sent.';
        return response;
    }
}

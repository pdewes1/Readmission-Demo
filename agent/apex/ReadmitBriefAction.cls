/** Agent action: one patient's checked brief. */
public with sharing class ReadmitBriefAction {
    public class Request {
        @InvocableVariable(label='Patient' description='Full name or patient ID, exactly as the user gave it' required=true)
        public String patient;
    }
    public class Response {
        @InvocableVariable(label='Brief' description='Brief with fact IDs. Show it word for word.')
        public String result;
    }

    @InvocableMethod(label='Get Patient Brief' description='Returns one patient\'s cited brief, red flags and care gaps. Read only.')
    public static List<Response> run(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request request : requests) {
            Response response = new Response();
            try {
                response.result = ReadmitBrief.build(request.patient).text;
            } catch (ReadmitData.PatientException e) {
                response.result = e.getMessage();
            }
            responses.add(response);
        }
        return responses;
    }
}

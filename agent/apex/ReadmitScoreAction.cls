/** Agent action: the recorded inputs and points behind a LACE score. No model is involved. */
public with sharing class ReadmitScoreAction {
    public class Request {
        @InvocableVariable(label='Patient' description='Full name or patient ID, exactly as the user gave it' required=true)
        public String patient;
    }
    public class Response {
        @InvocableVariable(label='Score drivers' description='Each input, its points and its fact ID. Show it word for word.')
        public String result;
    }

    @InvocableMethod(label='Explain Risk Score' description='Returns the recorded inputs and points behind one patient\'s LACE score. Read only. Does not predict.')
    public static List<Response> run(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request request : requests) {
            Response response = new Response();
            try {
                ReadmitData.Person person = ReadmitData.load(request.patient);
                List<String> lines = new List<String>{ person.name + ' (' + person.reference + '): LACE ' + person.lace + ', ' + person.tier };
                for (ReadmitData.Fact fact : person.facts) if (fact.kind == 'LaceScore') lines.add('- ' + fact.text + ' [' + fact.id + ']');
                if (lines.size() == 1) lines.add('The points behind this score are not in the record.');
                lines.add('LACE is a published index. 10 or more counts as high. It does not say why a patient might return.');
                response.result = String.join(lines, '\n');
            } catch (ReadmitData.PatientException e) {
                response.result = e.getMessage();
            }
            responses.add(response);
        }
        return responses;
    }
}

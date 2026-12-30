/** Agent action: who to contact next. The order comes from Snowflake, not from the model. */
public with sharing class ReadmitWorklistAction {
    public class Request {
        @InvocableVariable(label='How many' description='How many patients to list, 1 to 10. Default 5.' required=false)
        public Integer howMany;
    }
    public class Response {
        @InvocableVariable(label='Worklist' description='Patients in priority order')
        public String result;
    }

    @InvocableMethod(label='Get Discharge Worklist' description='Lists recently discharged heart failure patients to contact, in priority order. Read only.')
    public static List<Response> run(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request request : requests) {
            Integer howMany = request.howMany == null ? 5 : Math.min(10, Math.max(1, request.howMany));
            Response response = new Response();
            List<List<Object>> rows = ReadmitData.worklist(howMany);
            if (rows.isEmpty()) {
                response.result = 'No one is on the discharge worklist.';
            } else {
                List<String> lines = new List<String>{ 'Showing ' + rows.size() + ' of ' + number(rows[0][8]) + ', highest priority first:' };
                for (List<Object> row : rows) {
                    Date due = Date.valueOf(String.valueOf(row[3]).left(10));
                    lines.add((lines.size()) + '. ' + row[0] + ' ' + row[1] + ' (' + row[2] + '): contact due ' + String.valueOf(due) +
                        (due < Date.today() ? ' (past due)' : '') + ', LACE ' + number(row[4]) + ' ' + row[5] +
                        ', red flags ' + number(row[6]) + ', care gaps ' + number(row[7]));
                }
                response.result = String.join(lines, '\n');
            }
            responses.add(response);
        }
        return responses;
    }
    static Integer number(Object value) { return value == null ? 0 : Decimal.valueOf(String.valueOf(value)).intValue(); }
}

/**
 * Blocks an AI summary unless every sentence is backed by the facts it cites. Fails closed.
 * This is the only Apex in the agent: Flow has no way to parse the reply and compare numbers and drug names.
 */
public with sharing class ReadmitSummaryCheck {
    public class Request {
        @InvocableVariable(label='Model reply' description='The JSON the prompt template returned')
        public String reply;
        @InvocableVariable(label='Fact IDs' description='IDs of the facts the model was given')
        public List<String> factIds;
        @InvocableVariable(label='Fact texts' description='Text of each fact, in the same order as the IDs')
        public List<String> factTexts;
    }
    public class Response {
        @InvocableVariable(label='Passed') public Boolean passed = false;
        @InvocableVariable(label='Reason blocked') public String reason;
        @InvocableVariable(label='Summary lines') public String summary;
        @InvocableVariable(label='Call topic lines') public String topics;
    }
    class Line { String text; List<String> ids; }
    class Draft { List<Line> brief; List<Line> call_topics; }

    // Drug names a brief may mention only when a cited fact names them. A real list would come from RxNorm.
    static final Set<String> DRUGS = new Set<String>{
        'lisinopril', 'losartan', 'valsartan', 'sacubitril', 'entresto', 'enalapril', 'ramipril', 'candesartan',
        'carvedilol', 'metoprolol', 'bisoprolol', 'spironolactone', 'eplerenone', 'empagliflozin', 'dapagliflozin',
        'jardiance', 'farxiga', 'furosemide', 'lasix', 'torsemide', 'bumetanide', 'digoxin', 'hydralazine',
        'isosorbide', 'ivabradine', 'warfarin', 'apixaban', 'metformin', 'insulin', 'ibuprofen', 'naproxen', 'potassium chloride'
    };
    // Advice and prediction are the nurse's and the score's job, never the model's.
    static final Pattern ADVICE = Pattern.compile(
        '(?i)\\b(increase|decrease|raise|lower|double|halve|titrate|adjust|start|stop|discontinue|switch)\\b[^.]{0,40}\\b(dose|dosage|medication|medicine|drug|taking)\\b' +
        '|\\b(diagnos\\w*|prognosis|we recommend|i recommend|likely to be readmitted|will be readmitted|is eligible|qualifies for)\\b');
    static final Pattern NUMBERS = Pattern.compile('\\d+(\\.\\d+)?');

    @InvocableMethod(label='Check Summary Evidence' description='Checks that every sentence of an AI summary is backed by the facts it cites. Changes nothing.')
    public static List<Response> run(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request request : requests) responses.add(check(request));
        return responses;
    }

    static Response check(Request request) {
        Response response = new Response();
        if (request.factIds == null || request.factTexts == null || request.factIds.size() != request.factTexts.size()) {
            response.reason = 'the facts could not be read';
            return response;
        }
        Draft draft;
        try {
            Integer opens = request.reply.indexOf('{'), closes = request.reply.lastIndexOf('}');
            draft = (Draft) JSON.deserializeStrict(request.reply.substring(opens, closes + 1), Draft.class);
        } catch (Exception e) {
            response.reason = 'the reply was not in the expected format';
            return response;
        }
        if (draft.brief == null || draft.brief.isEmpty()) {
            response.reason = 'the brief was empty';
            return response;
        }
        Map<String, String> byId = new Map<String, String>();
        for (Integer i = 0; i < request.factIds.size(); i++) byId.put(request.factIds[i], request.factTexts[i]);

        List<Line> lines = new List<Line>(draft.brief);
        if (draft.call_topics != null) lines.addAll(draft.call_topics);
        for (Line line : lines) {
            response.reason = problem(line, byId);
            if (response.reason != null) return response;
        }
        response.passed = true;
        response.summary = render(draft.brief);
        response.topics = render(draft.call_topics);
        return response;
    }

    static String render(List<Line> lines) {
        List<String> shown = new List<String>();
        if (lines != null) for (Line line : lines) shown.add('- ' + line.text + ' [' + String.join(line.ids, ', ') + ']');
        return shown.isEmpty() ? null : String.join(shown, '\n');
    }

    static String problem(Line line, Map<String, String> byId) {
        if (line == null || String.isBlank(line.text)) return 'a sentence was empty';
        if (line.ids == null || line.ids.isEmpty()) return 'a sentence had no citation';
        String cited = '';
        for (String id : line.ids) {
            if (!byId.containsKey(id)) return 'a sentence cited ' + id + ', which is not one of this patient\'s facts';
            cited += ' ' + String.valueOf(byId.get(id)).toLowerCase();
        }
        Set<Decimal> known = numbers(cited);
        for (Decimal n : numbers(line.text)) {
            if (!known.contains(n)) return 'a sentence gave the number ' + n.toPlainString() + ', which its cited facts do not contain';
        }
        String text = line.text.toLowerCase();
        for (String drug : DRUGS) {
            if (text.contains(drug) && !cited.contains(drug)) return 'a sentence named ' + drug + ', which its cited facts do not contain';
        }
        if (text.contains('nurse') && !cited.contains('nurse')) return 'a sentence was a comment, not a recorded fact';
        if (ADVICE.matcher(line.text).find()) return 'a sentence gave clinical advice or a prediction';
        return null;
    }

    static Set<Decimal> numbers(String text) {
        Set<Decimal> found = new Set<Decimal>();
        Matcher m = NUMBERS.matcher(text);
        while (m.find()) found.add(Decimal.valueOf(m.group()).stripTrailingZeros());
        return found;
    }
}

/** Blocks a brief unless every sentence is backed by the facts it cites. Fails closed. */
public with sharing class ReadmitEvidenceCheck {
    public class Line { public String text; public List<String> ids; }
    public class Draft { public List<Line> brief; public List<Line> call_topics; }
    public class Result { public Boolean passed; public String reason; public Draft draft; }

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

    public static Result check(String reply, List<ReadmitData.Fact> facts) {
        Result result = new Result();
        result.passed = false;
        try {
            Integer opens = reply.indexOf('{'), closes = reply.lastIndexOf('}');
            result.draft = (Draft) JSON.deserializeStrict(reply.substring(opens, closes + 1), Draft.class);
        } catch (Exception e) {
            result.reason = 'the reply was not in the expected format';
            return result;
        }
        if (result.draft.brief == null || result.draft.brief.isEmpty()) {
            result.reason = 'the brief was empty';
            return result;
        }
        Map<String, String> byId = new Map<String, String>();
        for (ReadmitData.Fact fact : facts) byId.put(fact.id, fact.text);

        List<Line> lines = new List<Line>(result.draft.brief);
        if (result.draft.call_topics != null) lines.addAll(result.draft.call_topics);
        for (Line line : lines) {
            result.reason = problem(line, byId);
            if (result.reason != null) return result;
        }
        result.passed = true;
        return result;
    }

    static String problem(Line line, Map<String, String> byId) {
        if (line == null || String.isBlank(line.text)) return 'a sentence was empty';
        if (line.ids == null || line.ids.isEmpty()) return 'a sentence had no citation';
        String cited = '';
        for (String id : line.ids) {
            if (!byId.containsKey(id)) return 'a sentence cited ' + id + ', which is not one of this patient\'s facts';
            cited += ' ' + byId.get(id).toLowerCase();
        }
        Set<Decimal> known = numbers(cited);
        for (Decimal n : numbers(line.text)) {
            if (!known.contains(n)) return 'a sentence gave the number ' + n.toPlainString() + ', which its cited facts do not contain';
        }
        String text = line.text.toLowerCase();
        for (String drug : DRUGS) {
            if (text.contains(drug) && !cited.contains(drug)) return 'a sentence named ' + drug + ', which its cited facts do not contain';
        }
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

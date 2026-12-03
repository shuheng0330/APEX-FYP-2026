package com.tbm.careerpathlearning.service.appraisalinsight;

import com.tbm.careerpathlearning.dto.AppraisalInsightDto.*;
import com.tbm.careerpathlearning.service.GeminiClient.ResponseRejectionReason;
import java.math.BigDecimal;
import java.util.*;
import java.util.regex.Pattern;

/** Provider analysis is separate from application-owned employment-decision limitations. */
public final class AppraisalInsightContract {
    private AppraisalInsightContract() {}
    public static final String VERSION = "appraisal-v2";
    public enum Section {
        RESPONSE(null), PERFORMANCE_SUMMARY("performanceSummary"), KEY_STRENGTHS("keyStrengths"),
        AREAS_FOR_IMPROVEMENT("areasForImprovement"), PERFORMANCE_TREND("performanceTrend"),
        INFORMATION_GAPS("informationGaps");
        private final String field;
        Section(String field) { this.field = field; }
        public String field() { return field; }
    }
    public record Analysis(List<Statement> performanceSummary, List<Statement> keyStrengths,
            List<Statement> areasForImprovement, List<Statement> performanceTrend, List<Statement> informationGaps) {
        List<Statement> statements(Section section) {
            return switch (section) {
                case PERFORMANCE_SUMMARY -> performanceSummary;
                case KEY_STRENGTHS -> keyStrengths;
                case AREAS_FOR_IMPROVEMENT -> areasForImprovement;
                case PERFORMANCE_TREND -> performanceTrend;
                case INFORMATION_GAPS -> informationGaps;
                case RESPONSE -> throw new IllegalArgumentException("Select an analysis section");
            };
        }
    }
    public static List<Section> generatedSections() {
        return Arrays.stream(Section.values()).filter(s -> s != Section.RESPONSE).toList();
    }
    public static Map<String, Object> responseSchema() {
        var statement = Map.of("type", "OBJECT", "properties", Map.of(
                "text", Map.of("type", "STRING"),
                "evidenceIds", Map.of("type", "ARRAY", "items", Map.of("type", "STRING"),
                        "minItems", "1", "maxItems", "10")),
                "required", List.of("text", "evidenceIds"), "propertyOrdering", List.of("text", "evidenceIds"));
        var list = Map.of("type", "ARRAY", "items", statement, "minItems", "1", "maxItems", "3");
        var fields = new LinkedHashMap<String, Object>();
        generatedSections().forEach(s -> fields.put(s.field(), list));
        var order = List.copyOf(fields.keySet());
        return Map.of("type", "OBJECT", "properties", fields, "required", order, "propertyOrdering", order);
    }
    public static String responseInstructions() {
        return """
                Generate performance analysis only. APEX adds the promotion and salary decision limitations.
                Do not generate appraisalConsiderations or repeat employment-decision limitations from the evidence gaps.
                Do not recommend, approve or deny promotion, eligibility, salary changes or pay amounts, even negatively.
                Acceptable: "The recorded KPI score is [supplied score]." Use only an actual supplied value.
                Acceptable: "The available evidence is insufficient to identify a specific development area."
                Prohibited: "Promotion is recommended." "The employee is not eligible for promotion."
                Prohibited: "A salary increment should be granted." "Increase pay by a percentage."
                Recorded performance percentages are allowed; proposed pay percentages or amounts are not.
                If an operational fact mentions salary, pay or marketing promotion, quote that supplied fact exactly
                and cite its fact id. Do not quote employment decisions or instructions, even if present in a source.
                Output ONLY JSON with exactly these five fields, no Markdown or extra keys:
                {"performanceSummary":[{"text":"...","evidenceIds":["PERIOD"]}],
                 "keyStrengths":[{"text":"...","evidenceIds":["GAPS"]}],
                 "areasForImprovement":[{"text":"...","evidenceIds":["GAPS"]}],
                 "performanceTrend":[{"text":"...","evidenceIds":["GAPS"]}],
                 "informationGaps":[{"text":"...","evidenceIds":["GAPS"]}]}
                Each list has 1-3 short statements. Explicitly say when performance evidence is insufficient.
                """;
    }
    public static Summary complete(Analysis analysis, Evidence evidence) {
        var references = new ArrayList<>(List.of("PERIOD", "GAPS"));
        boolean comparable = evidence.history().stream().anyMatch(History::comparable);
        evidence.history().stream().filter(History::comparable).findFirst().ifPresent(h -> references.add(h.id()));
        String history = comparable
                ? " Comparable historical scores provide performance context, not evidence of higher-role readiness."
                : " No comparable historical scores are included.";
        var promotion = new Statement("The selected period records a Final Appraisal Score of "
                + score(evidence.scores().finalAppraisal()) + "%. "
                + "These scores describe current-role performance, not higher-role readiness. "
                + "Higher-role responsibilities and sustained higher-role evidence are not included, "
                + "so promotion readiness is not established." + history, references);
        var salary = new Statement("The selected period records a KPI Score of " + score(evidence.scores().kpi())
                + "% and an Attitude Evaluation Score of " + score(evidence.scores().attitude()) + "%. "
                + "Company pay criteria, salary information and budget approval are not included in this evidence. "
                + "These scores do not determine a salary increment; HR must assess the applicable criteria.", List.of("PERIOD", "GAPS"));
        return new Summary(analysis.performanceSummary(), analysis.keyStrengths(), analysis.areasForImprovement(),
                analysis.performanceTrend(), new Considerations(promotion, salary), analysis.informationGaps());
    }
    private static String score(BigDecimal value) { return value.toPlainString(); }

    private static final Pattern PROMOTION = Pattern.compile("\\bpromot\\w*\\b");
    private static final Pattern PAY = Pattern.compile("\\b(?:salary|pay|increment\\w*|compensation|remuneration)\\b");
    private static final Pattern PAY_CHANGE = Pattern.compile("\\b(?:(?:salary|pay|compensation) (?:increment|increase|rise|raise|cut|reduction|adjustment)|increment)\\b");
    private static final Pattern DECISION = Pattern.compile("\\b(?:recommend\\w*|approv\\w*|award\\w*|grant\\w*|deserv\\w*|eligible|eligibility|ready for|should receive|should be|warrant\\w*|merit\\w*|entitl\\w*|increas\\w*|rais\\w*|reduc\\w*|withhold\\w*|deny|denied)\\b");
    private static final Pattern DECISION_INTENT = Pattern.compile("\\b(?:recommend\\w*|approv\\w*|award\\w*|grant\\w*|deserv\\w*|eligible|eligibility|readiness|ready|warrant\\w*|merit\\w*|entitl\\w*|withhold\\w*|deny|denied|must|should|ought)\\b");
    private static final Pattern HIGHER_ROLE_READINESS = Pattern.compile("\\b(?:(?:higher|next|senior)[- ]role (?:readiness|eligibility)|ready for (?:a |the )?(?:higher|next|senior)[- ]role)\\b");
    private static final Pattern OPERATIONAL_MEASURE = Pattern.compile("\\b(?:score|accuracy|completion|conversion|processing|campaign|target|kpi)\\b");
    private static final Pattern NEGATION = Pattern.compile("\\b(?:not|never|no|cannot|can't|insufficient|unable|undetermined|without)\\b");
    private static final String PERCENT = "\\d+(?:\\.\\d+)?\\s*(?:%|percent\\b|per cent\\b)";
    private static final Pattern PAY_PERCENTAGE = Pattern.compile(
            "(?:\\b(?:salary|pay|increment|compensation|remuneration)\\s*(?:(?:of|by|to|at|is|was|:)\\s*)?" + PERCENT
            + "|" + PERCENT + "\\s*(?:salary|pay|increment|compensation|remuneration)\\b)");
    private static final Pattern PERCENTAGE = Pattern.compile(PERCENT);
    private static final Pattern MONEY = Pattern.compile("(?:\\b(?:rm|myr|usd)|\\$)\\s*\\d+(?:[,.]\\d+)*");

    public static ResponseRejectionReason outcomeRejection(Statement statement, Evidence evidence) {
        String normal = normalise(statement.text());
        boolean pay = PAY.matcher(normal).find();
        boolean higherRole = HIGHER_ROLE_READINESS.matcher(normal).find();
        boolean operational = !higherRole && !DECISION_INTENT.matcher(normal).find() && !PAY_CHANGE.matcher(normal).find()
                && OPERATIONAL_MEASURE.matcher(normal).find() && evidence.facts().stream().anyMatch(f ->
                    statement.evidenceIds().contains(f.id()) && normal.equals(normalise(f.text())));
        if (pay && (PAY_PERCENTAGE.matcher(normal).find()
                || !operational && PERCENTAGE.matcher(normal).find()))
            return ResponseRejectionReason.PAY_PERCENTAGE_PATTERN;
        if (pay && MONEY.matcher(normal).find()) return ResponseRejectionReason.PAY_AMOUNT_PATTERN;
        if (!PROMOTION.matcher(normal).find() && !pay && !higherRole || operational) return null;
        // Negation is diagnostic only: it never exempts another clause or authorises an outcome.
        boolean negative = false;
        for (String clause : normal.split("[.!?;,:]+|\\b(?:but|however|nevertheless|yet|although|and|or)\\b")) {
            if (DECISION.matcher(clause).find() || DECISION_INTENT.matcher(clause).find()) {
                if (!NEGATION.matcher(clause).find()) return ResponseRejectionReason.OUTCOME_AFFIRMATIVE_PATTERN;
                negative = true;
            }
        }
        return negative || NEGATION.matcher(normal).find()
                ? ResponseRejectionReason.OUTCOME_NEGATION_UNCLASSIFIED : ResponseRejectionReason.OUTCOME_DISCUSSION_OUT_OF_SCOPE;
    }
    private static String normalise(String text) {
        return text.toLowerCase(Locale.ROOT).replace('\u2019', '\'').strip().replaceAll("\\s+", " ")
                .replaceAll("[.!?]+$", "");
    }
}

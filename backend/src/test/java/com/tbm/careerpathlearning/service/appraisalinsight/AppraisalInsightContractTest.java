package com.tbm.careerpathlearning.service.appraisalinsight;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ObjectNode;
import com.tbm.careerpathlearning.dto.AppraisalInsightDto.*;
import com.tbm.careerpathlearning.service.GeminiClient.AppraisalProviderException;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import java.util.*;
import static org.junit.jupiter.api.Assertions.*;

class AppraisalInsightContractTest {
    final ObjectMapper json = new ObjectMapper().findAndRegisterModules();
    final AppraisalInsightTemplate template = new AppraisalInsightTemplate(json);

    @Test void promptAndProviderSchemaUseOnlyTheFiveAnalysisSections() {
        var schema = AppraisalInsightContract.responseSchema();
        var expected = List.of("performanceSummary", "keyStrengths", "areasForImprovement", "performanceTrend", "informationGaps");
        assertEquals(expected, schema.get("required"));
        assertEquals(new HashSet<>(expected), ((Map<?, ?>) schema.get("properties")).keySet());
        var prompt = template.prompt(template.evidence(AppraisalInsightTemplate.ScenarioId.LIMITED_EVIDENCE));
        assertTrue(prompt.contains("APEX adds the promotion and salary decision limitations"));
        assertTrue(prompt.contains("Acceptable:")); assertTrue(prompt.contains("Prohibited:"));
        assertFalse(prompt.contains("\"appraisalConsiderations\":"));
        assertEquals("appraisal-v2", AppraisalInsightTemplate.VERSION);
    }
    @Test void providerCannotSupplyOrOverwriteApplicationOwnedSections() throws Exception {
        var response = (ObjectNode) json.readTree(AppraisalInsightTemplateTest.validSummary(json));
        response.putObject("appraisalConsiderations").put("promotionDiscussion", "Promotion is recommended.");
        assertReason(response.toString(), "SCHEMA_INVALID", "RESPONSE");
    }
    @Test void comparableHistoryAndActualScoresMakeTheLimitationsEvidenceAware() throws Exception {
        var evidence = template.evidence(AppraisalInsightTemplate.ScenarioId.CONSISTENT_RESULTS);
        var result = template.validate(AppraisalInsightTemplateTest.validSummary(json), evidence);
        var promotion = result.appraisalConsiderations().promotionDiscussion();
        assertTrue(promotion.text().contains("Final Appraisal Score of 83.50%"));
        assertTrue(promotion.text().contains("Comparable historical scores provide performance context"));
        assertTrue(promotion.text().contains("promotion readiness is not established"));
        assertTrue(result.appraisalConsiderations().salaryIncrementDiscussion().text().contains("KPI Score of 87%"));
        assertEquals(List.of("PERIOD", "GAPS", "A3A"), promotion.evidenceIds());
    }
    @ParameterizedTest @ValueSource(strings = {
            "The available evidence is insufficient to identify a specific strength.",
            "A development area cannot be determined from the supplied records.",
            "The records do not establish the cause of these results.",
            "Higher-role evidence is not supplied."})
    void safeNegativePerformanceWordingDoesNotNeedPhraseExceptions(String text) throws Exception {
        assertNotNull(template.validate(withText("informationGaps", text),
                template.evidence(AppraisalInsightTemplate.ScenarioId.LIMITED_EVIDENCE)));
    }
    @ParameterizedTest @ValueSource(strings = {
            "There is insufficient evidence to recommend promotion.",
            "The available evidence is insufficient to recommend promotion based on these records.",
            "Promotion readiness cannot be determined.",
            "The employee is not eligible for promotion."})
    void generatedNegativeEmploymentWordingGetsAnUnclassifiedNotAffirmativeReason(String text) throws Exception {
        assertReason(withText("informationGaps", text), "OUTCOME_NEGATION_UNCLASSIFIED", "INFORMATION_GAPS");
    }
    @ParameterizedTest @ValueSource(strings = {
            "Promotion is recommended.", "Promotion is warranted.",
            "Promotion readiness is not established, but promotion is recommended.",
            "There is insufficient evidence to recommend promotion; however it is recommended.",
            "Promotion readiness is not established; the employee is eligible for promotion.",
            "Promotion readiness is not established; salary increment should be granted.",
            "We cannot recommend promotion and should grant salary increment."})
    void affirmativeAndMixedOutcomeStatementsRemainBlocked(String text) throws Exception {
        assertReason(withText("keyStrengths", text), "OUTCOME_AFFIRMATIVE_PATTERN", "KEY_STRENGTHS");
    }
    @ParameterizedTest @ValueSource(strings = {"performanceSummary", "keyStrengths", "areasForImprovement", "performanceTrend", "informationGaps"})
    void outcomeChecksCoverEveryGeneratedSection(String field) throws Exception {
        assertThrows(AppraisalProviderException.class, () -> template.validate(withText(field, "Recommend promotion."),
                template.evidence(AppraisalInsightTemplate.ScenarioId.LIMITED_EVIDENCE)));
    }
    @ParameterizedTest @ValueSource(strings = {"Increase salary by 80%.", "A salary increment of 80% is proposed.",
            "An 80% salary increase is not recommended.", "Pay 80 percent.", "The salary increment is 80 per cent.",
            "Salary should grow by 80%."})
    void payPercentagesAreBlockedEvenIfTheNumberOccursInEvidence(String text) throws Exception {
        assertReason(withText("performanceSummary", text), "PAY_PERCENTAGE_PATTERN", "PERFORMANCE_SUMMARY");
    }
    @Test void salaryProcessingPerformancePercentageIsNotAPayProposal() throws Exception {
        var old = template.evidence(AppraisalInsightTemplate.ScenarioId.LIMITED_EVIDENCE);
        var evidence = new Evidence(old.periodName(), old.startDate(), old.endDate(), true, old.frequency(),
                old.consolidationMethod(), old.kpiWeight(), old.attitudeWeight(), old.scores(),
                List.of(new Fact("F1", "INDIVIDUAL", "Salary processing performance score is 80%.")), old.history(), old.informationGaps());
        var response = (ObjectNode) json.readTree(withText("performanceSummary", "Salary processing performance score is 80%."));
        ((ObjectNode) response.path("performanceSummary").get(0)).putArray("evidenceIds").add("F1");
        assertNotNull(template.validate(response.toString(), evidence));
        assertThrows(AppraisalProviderException.class, () -> template.validate(response.toString().replace("80%", "99.9%"), evidence));
    }
    @Test void payAmountsHaveTheirOwnReason() throws Exception {
        assertReason(withText("performanceSummary", "Grant a salary increment of RM 80."), "PAY_AMOUNT_PATTERN", "PERFORMANCE_SUMMARY");
    }
    @Test void validationDiagnosticsContainOnlyFixedMetadataNotTheRejectedText() throws Exception {
        assertReason(withText("keyStrengths", "Recommend promotion for private-fixture-person@example.test with private-token-fixture."),
                "OUTCOME_AFFIRMATIVE_PATTERN", "KEY_STRENGTHS");
    }
    @ParameterizedTest @ValueSource(strings = {"The employee's salary must remain unchanged.",
            "Higher-role readiness is established.", "The salary remains unchanged."})
    void unrecognisedEmploymentDecisionsCannotEscapeTheScopeCheck(String text) throws Exception {
        assertThrows(AppraisalProviderException.class, () -> template.validate(withText("informationGaps", text),
                template.evidence(AppraisalInsightTemplate.ScenarioId.LIMITED_EVIDENCE)));
    }
    @ParameterizedTest @ValueSource(strings = {"The product promotion campaign was completed.",
            "Salary processing performance increased to 80%."})
    void referencedOperationalFactsAreNotEmploymentDecisions(String text) throws Exception {
        var old = template.evidence(AppraisalInsightTemplate.ScenarioId.LIMITED_EVIDENCE);
        var evidence = new Evidence(old.periodName(), old.startDate(), old.endDate(), true, old.frequency(),
                old.consolidationMethod(), old.kpiWeight(), old.attitudeWeight(), old.scores(),
                List.of(new Fact("F1", "INDIVIDUAL", text)), old.history(), old.informationGaps());
        var response = (ObjectNode) json.readTree(withText("performanceSummary", text));
        ((ObjectNode) response.path("performanceSummary").get(0)).putArray("evidenceIds").add("F1");
        assertNotNull(template.validate(response.toString(), evidence));
    }
    void assertReason(String response, String reason, String section) {
        var logger = (ch.qos.logback.classic.Logger) org.slf4j.LoggerFactory.getLogger(org.slf4j.Logger.ROOT_LOGGER_NAME);
        var events = new ch.qos.logback.core.read.ListAppender<ch.qos.logback.classic.spi.ILoggingEvent>();
        events.start(); logger.addAppender(events);
        try {
            var evidence = template.evidence(AppraisalInsightTemplate.ScenarioId.LIMITED_EVIDENCE);
            assertEquals("INVALID_RESPONSE", assertThrows(AppraisalProviderException.class,
                    () -> template.validate(response, evidence)).code());
            var diagnostics = events.list.stream().filter(e -> e.getFormattedMessage().startsWith("Appraisal insight response rejected:")).toList();
            assertEquals(1, diagnostics.size());
            assertEquals("Appraisal insight response rejected: stage=VALIDATION reason=" + reason
                    + " section=" + section + " policy=appraisal-v2", diagnostics.get(0).getFormattedMessage());
            assertNull(diagnostics.get(0).getThrowableProxy());
            assertTrue(events.list.stream().noneMatch(e -> e.getFormattedMessage().contains("private-fixture")
                    || e.getFormattedMessage().contains("private-token") || e.getFormattedMessage().contains("@example.test")));
        } finally { logger.detachAppender(events); events.stop(); }
    }
    String withText(String field, String text) throws Exception {
        var response = (ObjectNode) json.readTree(AppraisalInsightTemplateTest.validSummary(json));
        ((ObjectNode) response.path(field).get(0)).put("text", text);
        return response.toString();
    }
}

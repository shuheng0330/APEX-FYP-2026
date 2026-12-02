package com.tbm.careerpathlearning.scheduler;

import com.tbm.careerpathlearning.config.SchemaPatchRunner;
import com.tbm.careerpathlearning.repository.EvaluationCycleRepository;
import com.tbm.careerpathlearning.repository.TrainingInvitationRepository;
import com.tbm.careerpathlearning.service.KpiNotificationScheduleService;
import com.tbm.careerpathlearning.service.TrainingRegistrationService;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.io.TempDir;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.context.event.ApplicationReadyEvent;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.scheduling.annotation.ScheduledAnnotationBeanPostProcessor;

import javax.sql.DataSource;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;

class BackgroundJobSwitchesTest {
    private static final String[] JOBS_OFF = {
            "training.workflow-scheduler.enabled=false",
            "evaluation.cycle-scheduler.enabled=false",
            "annual-kpi.notification-scheduler.enabled=false"
    };

    private final KpiNotificationScheduleService notifications = mock(KpiNotificationScheduleService.class);
    private final ApplicationContextRunner jobs = new ApplicationContextRunner()
            .withBean(TrainingInvitationRepository.class, () -> mock(TrainingInvitationRepository.class))
            .withBean(TrainingRegistrationService.class, () -> mock(TrainingRegistrationService.class))
            .withBean(EvaluationCycleRepository.class, () -> mock(EvaluationCycleRepository.class))
            .withBean(KpiNotificationScheduleService.class, () -> notifications)
            .withBean("annualKpiReviewClock", Clock.class,
                    () -> Clock.fixed(Instant.parse("2026-12-01T12:00:00Z"), ZoneOffset.UTC))
            .withUserConfiguration(TrainingScheduler.class, EvaluationCycleAutoScheduler.class,
                    KpiNotificationScheduler.class);

    @Test
    void periodicSchedulingRemainsEnabledByDefaultButCanBeDisabled() {
        var runner = new ApplicationContextRunner().withUserConfiguration(SchedulerConfig.class);
        runner.run(context -> assertThat(context).hasSingleBean(ScheduledAnnotationBeanPostProcessor.class));
        runner.withPropertyValues("apex.scheduling.enabled=false").run(context ->
                assertThat(context).doesNotHaveBean(ScheduledAnnotationBeanPostProcessor.class));
    }

    @Test
    void defaultsKeepTheJobsAndStartupScanEnabled() {
        jobs.run(context -> {
            assertThat(context).hasSingleBean(TrainingScheduler.class)
                    .hasSingleBean(EvaluationCycleAutoScheduler.class)
                    .hasSingleBean(KpiNotificationScheduler.class);
            publishReady(context.getSourceApplicationContext());
            verify(notifications).scanToday();
        });
    }

    @Test
    void eachJobCanBeDisabledWithoutDisablingTheOthers() {
        jobs.withPropertyValues(JOBS_OFF[0]).run(context ->
                assertThat(context).doesNotHaveBean(TrainingScheduler.class)
                        .hasSingleBean(EvaluationCycleAutoScheduler.class).hasSingleBean(KpiNotificationScheduler.class));
        jobs.withPropertyValues(JOBS_OFF[1]).run(context ->
                assertThat(context).hasSingleBean(TrainingScheduler.class)
                        .doesNotHaveBean(EvaluationCycleAutoScheduler.class).hasSingleBean(KpiNotificationScheduler.class));
        jobs.withPropertyValues(JOBS_OFF[2]).run(context -> {
            assertThat(context).hasSingleBean(TrainingScheduler.class)
                    .hasSingleBean(EvaluationCycleAutoScheduler.class).doesNotHaveBean(KpiNotificationScheduler.class);
            publishReady(context.getSourceApplicationContext());
            verifyNoInteractions(notifications);
        });
    }

    @Test
    void patchRunnerCanApplyPatchesWithBackgroundJobsOff(@TempDir Path patchDirectory) throws Exception {
        Files.writeString(patchDirectory.resolve("P001__configuration_test.sql"),
                "CREATE TABLE configuration_test (id INTEGER PRIMARY KEY); INSERT INTO configuration_test VALUES (1);");
        var dataSource = new JdbcDataSource();
        dataSource.setURL("jdbc:h2:mem:job-switches-" + UUID.randomUUID() + ";DB_CLOSE_DELAY=-1");
        jobs.withUserConfiguration(SchedulerConfig.class, SchemaPatchRunner.class)
                .withBean(DataSource.class, () -> dataSource)
                .withBean("entityManagerFactory", Object.class, Object::new)
                .withPropertyValues(JOBS_OFF)
                .withPropertyValues("apex.scheduling.enabled=false", "training.schema-patches.enabled=true",
                        "training.schema-patches.location=" + patchDirectory.toUri() + "*.sql")
                .run(context -> {
                    assertThat(context).hasSingleBean(SchemaPatchRunner.class)
                            .doesNotHaveBean(ScheduledAnnotationBeanPostProcessor.class)
                            .doesNotHaveBean(KpiNotificationScheduler.class);
                    publishReady(context.getSourceApplicationContext());
                    verifyNoInteractions(notifications);
                    try (var connection = dataSource.getConnection(); var statement = connection.createStatement();
                         var rows = statement.executeQuery("SELECT name FROM schema_patch")) {
                        assertThat(rows.next()).isTrue();
                        assertThat(rows.getString(1)).isEqualTo("P001__configuration_test.sql");
                        assertThat(rows.next()).isFalse();
                    }
                });
    }

    private static void publishReady(ConfigurableApplicationContext context) {
        context.publishEvent(new ApplicationReadyEvent(new SpringApplication(BackgroundJobSwitchesTest.class),
                new String[0], context, Duration.ZERO));
    }
}

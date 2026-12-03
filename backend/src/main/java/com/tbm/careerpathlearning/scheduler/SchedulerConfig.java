package com.tbm.careerpathlearning.scheduler;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

@Configuration
@EnableScheduling
@ConditionalOnProperty(name = "apex.scheduling.enabled", havingValue = "true", matchIfMissing = true)
public class SchedulerConfig {
}

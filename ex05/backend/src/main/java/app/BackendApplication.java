package app;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.CommandLineRunner;
import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import org.springframework.context.annotation.Bean;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

@SpringBootApplication
@RestController
public class BackendApplication {

    private static final Logger log = LoggerFactory.getLogger(BackendApplication.class);

    @Value("${ENV:dev}")
    private String env;

    public static void main(String[] args) {
        SpringApplication.run(BackendApplication.class, args);
    }

    @GetMapping("/")
    public Map<String, String> info() {
        return Map.of("app", "backend", "env", env, "host", System.getenv().getOrDefault("HOSTNAME", "?"));
    }

    // Startup DB check in a background thread so the web server (and /actuator/health) still comes up when the DB is unreachable.
    @Bean
    CommandLineRunner dbCheck(JdbcTemplate jdbc, @Value("${spring.datasource.url}") String url) {
        return args -> new Thread(() -> {
            for (int attempt = 1; attempt <= 10; attempt++) {
                try {
                    String version = jdbc.queryForObject("SELECT version()", String.class);
                    log.info("Connected to database {} -> {}", url, version);
                    return;
                } catch (Exception e) {
                    Throwable root = e;
                    while (root.getCause() != null) root = root.getCause();
                    log.error("Cannot connect to database {} (attempt {}/10): {}", url, attempt, root.getMessage());
                    try { Thread.sleep(3000); } catch (InterruptedException ie) { return; }
                }
            }
            log.error("Giving up connecting to database {}", url);
        }, "db-check").start();
    }
}

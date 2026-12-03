# Keeping TentFlow healthy

## The two different security emails

**“Workflow will be disabled soon”** means GitHub has seen little repository
activity. Public repositories can have scheduled workflows disabled after 60
days without activity. It does not mean CodeQL or Trivy found a vulnerability.

**“Run failed: Container security”** means a particular run failed. Open the
failed job and inspect its first failed step. A build error, a download error,
and a vulnerability finding need different fixes.

## Keep the scans available

1. Open the repository's **Actions** tab on GitHub.
2. Select **CodeQL**, then **Container security**. If either shows an **Enable
   workflow** button, enable it.
3. Both workflows support **Run workflow** on `main` for an immediate check.
4. Review Dependabot pull requests and security results regularly. Merge
   tested dependency updates instead of leaving old releases indefinitely.

A real maintenance commit adds repository activity, but does not permanently
exempt the repository from GitHub's 60-day rule. Do not rely on scheduled runs
themselves to keep a dormant repository active. Re-enable schedules when GitHub
disables them. See [GitHub's workflow documentation](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows).

## Fix a container vulnerability report

1. Open the failed **Container security** run. The
   `container-security-report` artifact contains `trivy-report.json`, including
   affected packages, installed versions, and available fixes. If there is no
   report, inspect the build/scanner setup logs first.
2. For Java libraries, update the Spring Boot parent to an appropriate patched
   release. Prefer its compatible dependency set over unrelated version pins.
   Check any explicit pins, which override Spring Boot's versions.
3. For Alpine or Java runtime findings, rebuild with fresh base images and OS
   packages. The scan and release workflows use `pull: true` and
   `no-cache: true` for this reason.
4. Run `./mvnw clean verify` with Java 21 and Docker running. It checks tests,
   Checkstyle, SpotBugs, and coverage.
5. Push a fix branch, open a pull request, and wait for all required checks.
   Keep the HIGH/CRITICAL gate enabled; do not hide findings to make it green.
6. After merging, check the new `main` runs and redeploy the tested image to the
   hosting provider. Updating GitHub alone does not update an already running
   container unless the host is configured to deploy it.

The current gate fails on HIGH/CRITICAL findings with available fixes.
`ignore-unfixed: true` means a passing scan is not a claim that every possible
vulnerability is absent. New advisories can make an unchanged image fail later.

## December 2026 maintenance

Run `46813739656` built successfully, then reported 12 fixable HIGH/CRITICAL
Java findings: Jackson 2.21.4, Jackson 3.1.4, and Spring WebMVC 7.0.8. Its Alpine
scan had no findings at that threshold. Spring Boot 4.0.10 manages Jackson
2.21.8/3.1.8 and Spring Framework 7.0.11, along with newer Tomcat and PostgreSQL
driver versions. The obsolete Tomcat and PostgreSQL overrides were removed.

The application version stays `1.0.1` during this maintenance work. Do not move
the existing `v1.0.1` tag: it identifies the original release. If publishing a
new release, first update the project's own Maven version, merge it, then tag
that commit with the matching version. The release workflow checks this.

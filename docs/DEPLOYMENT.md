# Deploying TentFlow

## Local production-shaped deployment

1. If `.env` does not exist, create it without overwriting an existing file:

   ```shell
   [ -f .env ] || cp .env.example .env
   ```

2. Generate `TENTFLOW_JWT_SECRET` with `openssl rand -base64 32` and paste it
   into `.env`.
3. Set a non-default database password. The PostgreSQL volume uses its password
   when first initialized, so do not casually replace the password in an
   existing `.env`.
4. Set both bootstrap administrator values for a new administrator, or leave
   both empty when a known administrator already exists. Bootstrap creates only;
   it does not reset an existing account's password.
5. If host port 5432 is occupied, set `TENTFLOW_DATABASE_PORT` to a free port
   such as `55432`.
6. If host port 8080 is occupied, set `TENTFLOW_APPLICATION_HOST_PORT` to a free
   port such as `18080`.
7. Run:

   ```shell
   docker compose --profile full up --build --detach --wait
   ```

8. Open `/readyz`, then the application root.
9. Sign in successfully and save the administrator credentials before removing
   bootstrap configuration.
10. Run the smoke test without putting the password in shell history:

    ```shell
    export TENTFLOW_ADMIN_EMAIL='YOUR_ADMIN_EMAIL'
    read -r -s "TENTFLOW_ADMIN_PASSWORD?Admin password: "
    printf '\n'
    export TENTFLOW_ADMIN_PASSWORD
    ./scripts/smoke-test.sh
    unset TENTFLOW_ADMIN_EMAIL TENTFLOW_ADMIN_PASSWORD
    ```

11. Set both bootstrap values to empty, clear any exported bootstrap variables,
    recreate the application service, and verify login again:

    ```shell
    unset TENTFLOW_BOOTSTRAP_ADMIN_EMAIL
    unset TENTFLOW_BOOTSTRAP_ADMIN_PASSWORD
    docker compose --profile full up \
      --detach \
      --force-recreate \
      --wait \
      application
    ```

Compose publishes the application port only. Management port 8081 exists only
on the Compose network. The application container has a read-only filesystem,
drops Linux capabilities, prevents privilege escalation, and runs as UID 10001.

## Render Blueprint

1. Push the finished repository to GitHub and ensure every required check is
   green on `main`.
2. In Render, choose **New → Blueprint** and connect the repository containing
   `render.yaml`.
3. Review the proposed `tentflow` web service and `tentflow-database` database.
4. When prompted during initial Blueprint creation, supply both bootstrap
   values: `TENTFLOW_BOOTSTRAP_ADMIN_EMAIL` and
   `TENTFLOW_BOOTSTRAP_ADMIN_PASSWORD`.
5. Use a new administrator email and a unique 12–72-byte password. Save them in
   a password manager before applying the Blueprint.
6. Render generates the Base64 256-bit JWT secret and supplies the database
   connection, username, and password values. Do not paste local `.env`
   secrets into Render.
7. Wait until `/readyz` is healthy, open the generated HTTPS URL, and sign in.
   Landing on the home page after login is successful authentication.
8. Open the staff workspace and verify the administrator features.
9. Remove both bootstrap variables from the web service environment together,
   save, and redeploy.
10. Wait for `/readyz`, then sign in again to prove the administrator remains
    stored as a bcrypt hash.
11. Run the smoke script:

    ```shell
    export TENTFLOW_BASE_URL='https://YOUR-SERVICE.onrender.com'
    export TENTFLOW_ADMIN_EMAIL='YOUR_ADMIN_EMAIL'
    read -r -s "TENTFLOW_ADMIN_PASSWORD?Admin password: "
    printf '\n'
    export TENTFLOW_ADMIN_PASSWORD
    ./scripts/smoke-test.sh
    unset TENTFLOW_BASE_URL TENTFLOW_ADMIN_EMAIL TENTFLOW_ADMIN_PASSWORD
    ```

Do not commit the generated service URL as if it were guaranteed to exist.
Blueprint creation belongs to the repository owner and can be removed or
renamed independently of the code.

## Free versus always-on hosting

A Render free web service can sleep after inactivity, so the first request may
require a cold start. A free PostgreSQL database expires and does not provide
backups. That is suitable only for a temporary portfolio demonstration. Choose
paid web and database plans and configure backups for an always-on durable site.

## Required runtime configuration

| Variable | Purpose |
| --- | --- |
| `TENTFLOW_DATABASE_URL` | JDBC URL, or `postgresql://` URI in the container |
| `TENTFLOW_DATABASE_USERNAME` | PostgreSQL user |
| `TENTFLOW_DATABASE_PASSWORD` | PostgreSQL password |
| `TENTFLOW_DATABASE_CA_CERT_BASE64` | Optional Base64-encoded public CA certificate for a managed PostgreSQL service; enables certificate and hostname verification |
| `TENTFLOW_JWT_SECRET` | Base64 value decoding to at least 32 random bytes |
| `SPRING_PROFILES_ACTIVE` | Use `production` when deployed |
| `TENTFLOW_COOKIE_SECURE` | Keep `true` behind HTTPS |
| `TENTFLOW_BOOTSTRAP_ADMIN_EMAIL` | Optional first-run administrator pair |
| `TENTFLOW_BOOTSTRAP_ADMIN_PASSWORD` | Optional first-run administrator pair |

`PORT` is supplied by Render and honored by the application and container
health check. `TENTFLOW_MANAGEMENT_PORT` defaults to 8081 and must remain
internal.

## Connecting a managed database with its own CA

The container can connect to providers such as Aiven without changing Java code.
For a fresh demo database, Flyway creates the schema on first startup.

1. Select the provider's **Free** plan explicitly. A trial with credits is a
   separate plan and can expire. In Aiven, confirm the current plan is
   `Free-1-1gb`, with a monthly price of **Free**, before using it.
2. Download the database's **CA certificate** from its connection page. This is
   a public certificate, not a password or private key.
3. Convert the downloaded certificate to one line of Base64. On macOS, in the
   folder containing the downloaded `ca.pem` file, run:

   ```shell
   base64 < ca.pem | tr -d '\n'
   printf '\n'
   ```

4. Set the hosting service's environment variables:
   - `TENTFLOW_DATABASE_URL`: `jdbc:postgresql://HOST:PORT/defaultdb`, using the
     actual host and port from Aiven. Leave out the username, password, and SSL
     query options. Keep the database name shown by the provider if different.
   - `TENTFLOW_DATABASE_USERNAME` and `TENTFLOW_DATABASE_PASSWORD`: the separate
     connection values shown by the provider. Keep the password in the hosting
     service's secret settings, outside Git.
   - `TENTFLOW_DATABASE_CA_CERT_BASE64`: the single-line output from step 3.
   - `TENTFLOW_DATABASE_POOL_MAX_SIZE`: `2` for this small demo.
   - `TENTFLOW_DATABASE_POOL_MIN_IDLE`: `0`.
5. The container writes the certificate into a private temporary directory and
   adds `sslmode=verify-full` and `sslrootcert` to the JDBC URL. Invalid
   certificates or conflicting SSL options stop startup. Keep this verification
   enabled; do not work around connection errors with a non-validating factory.
6. Apply the other production variables above, deploy, and verify `/readyz`
   before trying registration or login. The first administrator still needs the
   bootstrap email/password pair. Remove both bootstrap settings after a
   successful login; the database keeps the account.

This certificate option is handled by `docker-entrypoint.sh`. A local
`./mvnw spring-boot:run` does not execute that script; for local JVM runs, use a
JDBC URL with `sslmode=verify-full` and an `sslrootcert` path to the downloaded
certificate instead.

Aiven's Free service can be powered off after inactivity. Free app hosts also
have CPU, RAM, and sleep limits; a free database alone does not host the website.
Check the provider's current limits before choosing an app host.

### Settings for a small demo container

For a 512 MB container with 0.25 vCPU, set these runtime environment variables
in the hosting dashboard; do not change the Dockerfile defaults for every host:

| Variable | Value |
| --- | --- |
| `JAVA_TOOL_OPTIONS` | `-Xms32m -Xmx192m -XX:+UseSerialGC -XX:MaxMetaspaceSize=160m -XX:ReservedCodeCacheSize=32m -Xss512k -XX:TieredStopAtLevel=1 -XX:+ExitOnOutOfMemoryError` |
| `SERVER_TOMCAT_THREADS_MAX` | `20` |
| `SERVER_TOMCAT_THREADS_MIN_SPARE` | `2` |
| `TENTFLOW_DATABASE_POOL_MAX_SIZE` | `2` |
| `TENTFLOW_DATABASE_POOL_MIN_IDLE` | `0` |

This configuration passed the booking smoke test before and after an application
restart in an ARM64 container limited to 512 MB and 0.25 vCPU. Memory use after
the second test was about 266 MiB. This is a demo baseline, not a load-test result;
allow at least three minutes for startup on a small CPU and check the deployed
service's logs and `/readyz`. A 256 MB container ran out of memory in testing.

For SnapDeploy, select `Dockerfile.snapdeploy` under **Advanced Options →
Dockerfile Path**, keep Build Context as `.`, leave Start Command empty, and
set Port to `8080`. This file explicitly selects ARM64 for both build stages,
includes the small-container settings above, and allows three minutes for
startup before counting health-check failures. The regular `Dockerfile` remains
portable for local builds and other hosts.

Choose **CPU → Small** and **I'm using an external / hosted PostgreSQL** when
the database prompt appears. Do not create a paid PostgreSQL add-on. In the
final detected-environment form, replace local example defaults with the Aiven
values: especially the database URL, username, password, and secure-cookie flag.
Add the public CA variable if missing. Never use the auto-detected truncated URL
containing `${TENTFLOW_DATABASE_HOST:localhost`. Keep both bootstrap values only
for the first successful administrator login, then remove them together.

SnapDeploy's free Small container matches these resource limits. Its published
[free-tier rules](https://snapdeploy.dev/docs/free-tier) include 100 running
container-hours per month, sleep after 15 idle minutes, and a browser-triggered
wake that can take about a minute. Scheduled TentFlow work runs only while the
app is awake. External database connections must use an allowed outbound port:
TCP 1–27017, excluding 3333 and 9000–9099. Check the actual Aiven port before
deploying; do not assume every Aiven database is reachable. Free deploy-on-push
can pause after 15 days without signing in to SnapDeploy.

## Rollback

1. Identify a previously green `v1.0.x` image/tag and its database migration
   compatibility.
2. Back up the database before changing runtime versions.
3. Deploy the earlier image. V1/V2 are forward-compatible within 1.0.x.
4. Check `/livez`, `/readyz`, login, and a read-only reservation route.
5. Run the complete smoke test only against an environment where its demo rows
   are acceptable.

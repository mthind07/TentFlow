#!/bin/sh
set -eu

#hosting providers may supply a standard PostgreSQL URI. The PostgreSQL JDBC driver needs a jdbc:postgresql URI
#while the username and password remain in their own environment variables. Never print the incoming URI because it is secret
case "${TENTFLOW_DATABASE_URL:-}" in
    postgresql://*)
        database_address=${TENTFLOW_DATABASE_URL#postgresql://}
        database_host_and_path=${database_address##*@}
        export TENTFLOW_DATABASE_URL="jdbc:postgresql://${database_host_and_path}"
        ;;
    postgres://*)
        database_address=${TENTFLOW_DATABASE_URL#postgres://}
        database_host_and_path=${database_address##*@}
        export TENTFLOW_DATABASE_URL="jdbc:postgresql://${database_host_and_path}"
        ;;
    jdbc:postgresql://*|"")
        #local JVM runs already use JDBC form, and an empty value lets Spring use the component-based localhost fallback in application.properties
        ;;
    *)
        echo "TENTFLOW_DATABASE_URL must use postgres://, postgresql://, or jdbc:postgresql://." >&2
        exit 64
        ;;
esac

#some managed databases use their own CA. Accept its public certificate through
#an environment variable so it does not have to be baked into the image.
#This option always verifies both the certificate chain and database hostname.
if [ -n "${TENTFLOW_DATABASE_CA_CERT_BASE64:-}" ]; then
    case "${TENTFLOW_DATABASE_URL:-}" in
        ""|*\?sslmode=*|*\&sslmode=*|*\?sslrootcert=*|*\&sslrootcert=*|*\?sslfactory=*|*\&sslfactory=*|*\?sslhostnameverifier=*|*\&sslhostnameverifier=*)
            echo "With TENTFLOW_DATABASE_CA_CERT_BASE64, set the database URL without SSL options; verify-full is added automatically." >&2
            exit 64
            ;;
    esac
    umask 077
    database_ca_directory=$(mktemp -d /tmp/tentflow-db-ca.XXXXXX)
    database_ca_file="${database_ca_directory}/root.crt"
    printf '%s' "$TENTFLOW_DATABASE_CA_CERT_BASE64" | base64 -d > "$database_ca_file"
    openssl x509 -in "$database_ca_file" -noout > /dev/null
    case "$TENTFLOW_DATABASE_URL" in
        *\?*) database_query_separator='&' ;;
        *) database_query_separator='?' ;;
    esac
    export TENTFLOW_DATABASE_URL="${TENTFLOW_DATABASE_URL}${database_query_separator}sslmode=verify-full&sslrootcert=${database_ca_file}"
fi

exec java -jar /app/tentflow.jar

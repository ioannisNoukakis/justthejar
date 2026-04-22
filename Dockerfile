# ── Stage 1: build the minimal JRE ───────────────────────────────────────────
FROM eclipse-temurin:25-jdk-alpine-3.23@sha256:d3f9f60ad2040582239e2977ee753d598787d8b064ca39a8e131860165dd81fb AS jre-builder
# Determine which modules (https://docs.oracle.com/en/java/javase/25/docs/api/index.html) your app actually needs:
#   1. mvn dependency:copy-dependencies
#   2. jdeps \
       #  --ignore-missing-deps \
       #  --print-module-deps \
       #  --multi-release HIGHEST_JAVA_VERSION \
       #  --class-path 'target/dependency/*' \
       #  -recursive \
       #  target/classes
RUN $JAVA_HOME/bin/jlink \
    --add-modules java.base,java.compiler,java.desktop,java.instrument,java.naming,java.net.http,java.prefs,java.rmi,java.scripting,java.security.jgss,java.security.sasl,java.sql,jdk.attach,jdk.jdi,jdk.jfr,jdk.management,jdk.net,jdk.unsupported \
    --strip-debug \
    --no-man-pages \
    --no-header-files \
    --compress=2 \
    --output /jre-minimal


# ── Stage 2: grab musl libc from Alpine ──────────────────────────────────────
FROM alpine:3.23@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11 AS libc-provider

# These are the only runtime libs the JVM actually needs under musl
RUN apk add --no-cache \
        musl \
        libgcc \
        libstdc++ \
        zlib

# ── Stage 3: assemble on scratch ─────────────────────────────────────────────
FROM scratch

# Non-root uid/gid — no useradd available on scratch, so we declare it directly
# in /etc/passwd and /etc/group as minimal flat files
COPY --from=jre-builder /etc/passwd /etc/passwd
COPY --from=jre-builder /etc/group  /etc/group

# musl + runtime libs (from /lib and /usr/lib on Alpine)
COPY --from=libc-provider /lib/        /lib/
COPY --from=libc-provider /usr/lib/    /usr/lib/

# The trimmed JRE
COPY --from=jre-builder /jre-minimal   /opt/jre

# TLS trust store — needed for any outbound HTTPS calls
COPY --from=jre-builder /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/

USER nobody

ENTRYPOINT ["/opt/jre/bin/java", "-version"]
# justthejar

Minimal Java runtime base image for running Spring Boot applications on **Alpine/musl**.

## Purpose

`justthejar` is a tiny runtime image built from a custom `jlink` JRE plus only the required Alpine runtime libraries.

- Uses **musl libc** runtime libraries from Alpine.
- Runs as non-root (`nobody`, uid/gid `65534`).
- Includes CA certificates for outbound HTTPS.
- Targets smaller attack surface and smaller image size than full JDK/JRE images.

> [!IMPORTANT]
> This image is **MUSL-based (Alpine)** and **NOT glibc-based**.  
> Native dependencies you copy into the runtime image must be compatible with **musl**.  
> If you need glibc-only binaries, use a glibc-based base image instead.

## Cookbook

### Finding the dependencies the jre needs

#### Glibc-based images

```bash
ldd /opt/java/openjdk/bin/java \
  | awk '{print $3}' \
  | grep '^/' \
  | xargs -I{} sh -c 'dpkg -S $(readlink -f {})'
```

#### Musl-based images

```bash
ldd /opt/java/openjdk/bin/java \
  | awk '{print $3}' \
  | grep '^/' \
  | xargs -I{} sh -c 'apk info --who-owns $(readlink -f {})'
```

This lists the shared libraries required by the `java` binary in a glibc-based image, and the corresponding packages
that provide them.

### Finding what the debs download/install

```bash
curl -O https://archive.ubuntu.com/.../something.deb

# List all contents (add grep '\.so' to filter shared libs)
dpkg-deb -c something.deb | grep '\.so'
```

## Build the images

All images are defined as a matrix in [`docker-bake.hcl`](./docker-bake.hcl) and built with **Docker Buildx Bake**.

### Using Make (recommended)

A [`Makefile`](./Makefile) wraps the common workflows:

| Target | Description |
|--------|-------------|
| `make all` | Build every image then run each one to verify the JVM loads *(default)* |
| `make bake` | Build all images in the matrix |
| `make test` | Run every built image and confirm `java -version` succeeds |

```bash
# Build + test everything
make all

# Build only
make bake

# Test only (images must already be built)
make test

# Override registry / version
make all REGISTRY=myrepo VERSION=1.2.3

# Test a single image
make run/justthejar-java21-full-glibc
```

### Using Docker Buildx Bake directly

Build everything (all Java versions × all variants):

```bash
docker buildx bake
```

Build a specific group (e.g. only `minimal` variants, or only Java 21):

```bash
docker buildx bake minimal
docker buildx bake java21
```

Build a single target:

```bash
docker buildx bake justthejar-java21-minimal
```

Override the registry or version at build time:

```bash
REGISTRY=myrepo VERSION=1.2.3 docker buildx bake
```

(Optional) verify a runtime image after building:

```bash
docker run --rm justthejar-java21-minimal:0.0.0
```

The default entrypoint prints `java -version`.

## Java executable location

> [!IMPORTANT]
> The path to the `java` binary differs between variants:
>
> | Variant | Java executable |
> |---------|----------------|
> | `minimal` (jlink) | `/opt/jre/bin/java` |
> | `full` | `/opt/java/openjdk/bin/java` |
>
> Make sure your `ENTRYPOINT` / `CMD` uses the correct path for the variant you are basing your app image on.

## Run Spring apps with this image

Use a writable tmp directory and explicitly point Java temp files to it:

```bash
docker run --rm -it \
  --tmpfs /tmp:rw,nosuid,size=256m,uid=65534,gid=65534 \
  YOUR_DOCKER_IMAGE_NAME \
  -Djava.io.tmpdir=/tmp
```

For Spring Boot, this JVM arg is commonly enough when your app (or libraries) needs temp files at runtime.

## Example: app image with extra dependencies

The pattern below installs native dependencies in an Alpine stage, then copies only required artifacts into your final
app image built **from `justthejar`**.

```dockerfile
####################################################
# Builder image (your Spring app build)
####################################################
FROM eclipse-temurin:25-jdk-alpine-3.23 AS BUILDER
WORKDIR /app
# Copy sources and build your app here
# Example output expected at /app/exploded/

####################################################
# Dependencies image
####################################################
FROM alpine:3.23 AS DEPENDENCIES

RUN apk add --no-cache ffmpeg
RUN echo "https://dl-cdn.alpinelinux.org/alpine/v3.16/main" >> /etc/apk/repositories \
    && apk add --no-cache --allow-untrusted libssl1.1

####################################################
# Runtime image
####################################################
FROM justthejar:0.0.0

WORKDIR /app

# Copy artefacts and set ownership in a single layer (avoids a separate chown layer)
COPY --from=BUILDER --chown=nobody:nobody /app/exploded/ /app/
COPY --from=DEPENDENCIES --chown=nobody:nobody /usr/bin/ffmpeg /usr/bin/ffmpeg
COPY --from=DEPENDENCIES --chown=nobody:nobody /usr/lib/libssl.so.1.1 /usr/lib/libssl.so.1.1
COPY --from=DEPENDENCIES --chown=nobody:nobody /usr/lib/libcrypto.so.1.1 /usr/lib/libcrypto.so.1.1

USER nobody

ENTRYPOINT ["/opt/jre/bin/java", "-cp", "BOOT-INF/classes:BOOT-INF/lib/*", "YOUR.MAIN.CLASS"]
```

## Notes and caveats

- Keep native binaries/libs (`ffmpeg`, OpenSSL, etc.) aligned with Alpine/musl compatibility.
- Avoid copying binaries from Debian/Ubuntu-based (glibc) stages into this runtime.
- If your app needs writable directories besides `/tmp`, mount or create them explicitly.


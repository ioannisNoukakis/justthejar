# justthejar

Minimal Java runtime base image for running Spring Boot applications on **Alpine/musl** or **Ubuntu/glibc**.

## Purpose

`justthejar` is a tiny runtime image built from a custom `jlink` JRE plus only the required runtime libraries.

Two libc flavours are published for each Java version and JRE variant:

| Flavour | Base OS      | libc      |
|---------|--------------|-----------|
| `musl`  | Alpine 3.23  | musl libc |
| `glibc` | Ubuntu Noble | glibc     |

- Runs as non-root (`nobody`, uid/gid `65534`).
- Includes CA certificates for outbound HTTPS.
- Targets smaller attack surface and smaller image size than full JDK/JRE images.

> [!IMPORTANT]
> Pick the flavour that matches your native dependencies:
>
> - **`musl`** — use this when your native binaries/libs are built for Alpine/musl.
> - **`glibc`** — use this when your native binaries/libs require glibc (e.g. copied from Debian/Ubuntu stages).
>
> Mixing incompatible native libraries with the wrong libc will cause runtime failures.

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

### Finding the uris for a glibc package

```bash
apt-get download --print-uris something
```

### Finding out what a glibc package installs

```bash
dpkg -L something
```

## Build the images

All images are defined as a matrix in [`docker-bake.hcl`](./docker-bake.hcl) and built with **Docker Buildx Bake**.

The full image name pattern is:

```
justthejar-java<VERSION>-<VARIANT>-<LIBC>:<TAG>
```

e.g. `justthejar-java21-minimal-musl:0.0.0` or `justthejar-java25-full-glibc:0.0.0`.

### Using Make (recommended)

A [`Makefile`](./Makefile) wraps the common workflows:

| Target      | Description                                                             |
|-------------|-------------------------------------------------------------------------|
| `make all`  | Build every image then run each one to verify the JVM loads *(default)* |
| `make bake` | Build all images in the matrix                                          |
| `make test` | Run every built image and confirm `java -version` succeeds              |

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

Build everything (all Java versions × all variants × all libc flavours):

```bash
docker buildx bake
```

Build a specific target:

```bash
docker buildx bake justthejar-java21-minimal-musl
docker buildx bake justthejar-java25-full-glibc
```

Override the registry or version at build time:

```bash
REGISTRY=myrepo VERSION=1.2.3 docker buildx bake
```

(Optional) verify a runtime image after building:

```bash
docker run --rm justthejar-java21-minimal-musl:0.0.0
docker run --rm justthejar-java21-minimal-glibc:0.0.0
```

The default entrypoint prints `java -version`.

## Java executable location

> [!IMPORTANT]
> The path to the `java` binary differs between JRE variants:
>
> | Variant | Java executable |
> |---------|----------------|
> | `minimal` (jlink) | `/opt/jre/bin/java` |
> | `full` | `/opt/java/openjdk/bin/java` |
>
> This path is the same regardless of the libc flavour (`musl` or `glibc`).  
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

Choose the base image flavour that matches your native dependencies.

### musl / Alpine-based native deps

```dockerfile
####################################################
# Builder image (your Spring app build)
####################################################
FROM eclipse-temurin:25-jdk-alpine-3.23 AS BUILDER
WORKDIR /app
# Copy sources and build your app here
# Example output expected at /app/exploded/

####################################################
# Dependencies image (Alpine/musl)
####################################################
FROM alpine:3.23 AS DEPENDENCIES

RUN apk add --no-cache ffmpeg

####################################################
# Runtime image (musl flavour)
####################################################
FROM justthejar-java25-minimal-musl:0.0.0

WORKDIR /app

COPY --from=BUILDER --chown=nobody:nobody /app/exploded/ /app/
COPY --from=DEPENDENCIES --chown=nobody:nobody /usr/bin/ffmpeg /usr/bin/ffmpeg

USER nobody

ENTRYPOINT ["/opt/jre/bin/java", "-cp", "BOOT-INF/classes:BOOT-INF/lib/*", "YOUR.MAIN.CLASS"]
```

### glibc / Ubuntu-based native deps

```dockerfile
####################################################
# Builder image (your Spring app build)
####################################################
FROM eclipse-temurin:25-jdk-noble AS BUILDER
WORKDIR /app
# Copy sources and build your app here
# Example output expected at /app/exploded/

####################################################
# Dependencies image (Ubuntu/glibc)
####################################################
FROM ubuntu:noble AS DEPENDENCIES

RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg && rm -rf /var/lib/apt/lists/*

####################################################
# Runtime image (glibc flavour)
####################################################
FROM justthejar-java25-minimal-glibc:0.0.0

WORKDIR /app

COPY --from=BUILDER --chown=nobody:nobody /app/exploded/ /app/
COPY --from=DEPENDENCIES --chown=nobody:nobody /usr/bin/ffmpeg /usr/bin/ffmpeg

USER nobody

ENTRYPOINT ["/opt/jre/bin/java", "-cp", "BOOT-INF/classes:BOOT-INF/lib/*", "YOUR.MAIN.CLASS"]
```

## Notes and caveats

- Keep native binaries/libs aligned with the libc flavour of the base image you choose:
    - **`musl`** images: copy native deps from Alpine-based stages.
    - **`glibc`** images: copy native deps from Debian/Ubuntu-based stages.
- If your app needs writable directories besides `/tmp`, mount or create them explicitly.

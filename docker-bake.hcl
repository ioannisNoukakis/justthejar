# ── Matrix axes ──────────────────────────────────────────────────────────────

variable "JAVA_VERSIONS" {
  default = ["21", "25"]
}

variable "JRE_VARIANTS" {
  default = ["minimal", "full"]
}

variable "LIBC_VARIANTS" {
  default = ["musl", "glibc"]
}

variable "REGISTRY" {
  default = "justthejar"
}

variable "VERSION" {
  default = "0.0.0"
}

# ── Per-version config ────────────────────────────────────────────────────────

variable "java_config" {
  default = {
    "21" = {
      musl = {
        base_image = "eclipse-temurin:21-jdk-alpine-3.23@sha256:bcc7ec7e8fef937ba9f01ee5f810361d722c6b5dbe19ac188ab7b25c1a4dd2c9"
        libc_image = "alpine:3.23@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11"
      }
      glibc = {
        base_image = "eclipse-temurin:21-jdk-noble@sha256:cfa5cae8f739b7b0113cd9410874718456b79a4f459e203aa0c5b6e7dcd1d7b2"
        libc_image = "ubuntu:noble-20260410@sha256:c4a8d5503dfb2a3eb8ab5f807da5bc69a85730fb49b5cfca2330194ebcc41c7b"
      }
    }
    "25" = {
      musl = {
        base_image = "eclipse-temurin:25-jdk-alpine-3.23@sha256:d3f9f60ad2040582239e2977ee753d598787d8b064ca39a8e131860165dd81fb"
        libc_image = "alpine:3.23@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11"
      }
      glibc = {
        base_image = "eclipse-temurin:25-jdk-noble@sha256:55e61d10afb0bd4526021c0082a5a181415d928cb709f84cea872cf12f0f0698"
        libc_image = "ubuntu:noble-20260410@sha256:c4a8d5503dfb2a3eb8ab5f807da5bc69a85730fb49b5cfca2330194ebcc41c7b"
      }
    }
  }
}

# ── Per-variant config ────────────────────────────────────────────────────────

variable "jre_config" {
  default = {
    "minimal" = {
      dockerfile       = "Dockerfile.jlink"
      # Check the modules here: https://docs.oracle.com/en/java/javase/25/docs/api/index.html
      modules          = "java.base,java.compiler,java.desktop,java.instrument,java.management,java.naming,java.net.http,java.prefs,java.scripting,java.security.jgss,java.security.sasl,java.sql,jdk.jfr,jdk.unsupported"
    }
    "full" = {
      dockerfile       = "Dockerfile.full"
      modules          = ""   # unused by Dockerfile.full / Dockerfile.full-glibc
    }
  }
}

# ── Targets ───────────────────────────────────────────────────────────────────

target "default" {
  matrix = {
    java    = JAVA_VERSIONS
    variant = JRE_VARIANTS
    libc    = LIBC_VARIANTS
  }

  name       = "justthejar-java${java}-${variant}-${libc}"
  dockerfile = "${jre_config[variant].dockerfile}-${libc}"

  args = {
    BASE_IMAGE    = java_config[java][libc].base_image
    LIBC_IMAGE    = java_config[java][libc].libc_image
    JLINK_MODULES = jre_config[variant].modules
  }

  tags = [
    "${REGISTRY}:java${java}-${variant}-${libc}-${VERSION}"
  ]

  platforms = ["linux/amd64"]
}
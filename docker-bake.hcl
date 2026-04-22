# ── Matrix axes ──────────────────────────────────────────────────────────────

variable "JAVA_VERSIONS" {
  default = ["21", "25"]
}

variable "JRE_VARIANTS" {
  default = ["minimal", "full"]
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
      base_image    = "eclipse-temurin:21-jdk-alpine-3.23@sha256:bcc7ec7e8fef937ba9f01ee5f810361d722c6b5dbe19ac188ab7b25c1a4dd2c9"
      libc_image    = "alpine:3.23@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11"
    }
    "25" = {
      base_image    = "eclipse-temurin:25-jdk-alpine-3.23@sha256:d3f9f60ad2040582239e2977ee753d598787d8b064ca39a8e131860165dd81fb"
      libc_image    = "alpine:3.23@sha256:5b10f432ef3da1b8d4c7eb6c487f2f5a8f096bc91145e68878dd4a5019afde11"
    }
  }
}

variable "jre_config" {
  default = {
    "minimal" = {
      dockerfile = "Dockerfile.jlink"
      modules    = "java.base,java.compiler,java.desktop,java.instrument,java.naming,java.net.http,java.prefs,java.rmi,java.scripting,java.security.jgss,java.security.sasl,java.sql,jdk.attach,jdk.jdi,jdk.jfr,jdk.management,jdk.net,jdk.unsupported"
    }
    "full" = {
      dockerfile = "Dockerfile.full"
      modules    = ""   # unused by Dockerfile.full
    }
  }
}

# ── Targets ───────────────────────────────────────────────────────────────────

target "default" {
  matrix = {
    java    = JAVA_VERSIONS
    variant = JRE_VARIANTS
  }

  name       = "justthejar-java${java}-${variant}"
  dockerfile = jre_config[variant].dockerfile

  args = {
    BASE_IMAGE = java_config[java].base_image
    LIBC_IMAGE = java_config[java].libc_image
    JLINK_MODULES = jre_config[variant].modules
  }

  tags = [
    "${REGISTRY}-java${java}-${variant}:${VERSION}"
  ]

  platforms = ["linux/amd64"]
}

# ── Convenience groups ────────────────────────────────────────────────────────

group "minimal" {
  targets = [for java in JAVA_VERSIONS : "justthejar-java${java}-minimal"]
}

group "full" {
  targets = [for java in JAVA_VERSIONS : "justthejar-java${java}-full"]
}

group "java21" {
  targets = [for variant in JRE_VARIANTS : "justthejar-java21-${variant}"]
}

group "java25" {
  targets = [for variant in JRE_VARIANTS : "justthejar-java25-${variant}"]
}
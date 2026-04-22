REGISTRY  ?= justthejar
VERSION   ?= 0.0.0

JAVA_VERSIONS := 21 25
JRE_VARIANTS  := minimal full
LIBC_VARIANTS := musl glibc

# Tag suffixes (without registry prefix — colons in targets break Make pattern rules)
TAGS := $(foreach java,$(JAVA_VERSIONS),\
          $(foreach variant,$(JRE_VARIANTS),\
            $(foreach libc,$(LIBC_VARIANTS),\
              java$(java)-$(variant)-$(libc))))

RUN_TARGETS := $(TAGS:%=run/%)

.PHONY: all bake test $(RUN_TARGETS)

## Build every image in the matrix
bake:
	docker buildx bake \
	  --set "*.args.VERSION=$(VERSION)" \
	  --load

## Run every image and verify the JVM boots
test: $(RUN_TARGETS)

## Build then test
all: bake test

# One rule per tag — full image ref is assembled in the recipe
$(RUN_TARGETS): run/%:
	@echo "──────────────────────────────────────────────"
	@echo "  Testing: $(REGISTRY):$*-$(VERSION)"
	@echo "──────────────────────────────────────────────"
	docker run -it --rm $(REGISTRY):$*-$(VERSION)

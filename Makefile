REGISTRY  ?= justthejar
VERSION   ?= 0.0.0

JAVA_VERSIONS := 21 25
JRE_VARIANTS  := minimal full
LIBC_VARIANTS := musl glibc

# Derive image names (without tag — colons in targets break Make pattern rules)
IMAGES := $(foreach java,$(JAVA_VERSIONS),\
            $(foreach variant,$(JRE_VARIANTS),\
              $(foreach libc,$(LIBC_VARIANTS),\
                $(REGISTRY)-java$(java)-$(variant)-$(libc))))

RUN_TARGETS := $(IMAGES:%=run/%)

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

# One rule per image — tag is appended in the recipe to avoid ':' in target names
$(RUN_TARGETS): run/%:
	@echo "──────────────────────────────────────────────"
	@echo "  Testing: $*:$(VERSION)"
	@echo "──────────────────────────────────────────────"
	docker run -it --rm $*:$(VERSION)


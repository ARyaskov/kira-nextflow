MODULE ?= kira/qc
ifeq ($(MODULE),kira/qc)
TOOL := kira-qc
VERSION := 0.5.0
INTEGRATION := tests/integration.py
EXAMPLES := tests/examples.py
else ifeq ($(MODULE),kira/scg)
TOOL := kira-scg
VERSION := 0.5.1
INTEGRATION := tests/scg.py
EXAMPLES := tests/scg.py --examples
else ifeq ($(MODULE),kira/bt)
TOOL := kira-bt
PACKAGE := kira-bio-tools
VERSION := 0.12.0
INTEGRATION := tests/bt.py
EXAMPLES := tests/bt.py --examples
else
$(error Unsupported MODULE, choose kira/qc, kira/scg or kira/bt)
endif
PACKAGE ?= $(TOOL)
IMAGE := $(PACKAGE):$(VERSION)-local
RELEASE_IMAGE := ghcr.io/aryaskov/$(PACKAGE):$(VERSION)-1
export NXF_DISABLE_CHECK_LATEST := true
export NFT_JAVA_ARGS ?= -Xmx512m
export PATH := $(CURDIR)/.tools/bin:$(PATH)

.PHONY: help doctor lint format validate test test-integration test-examples container-build container-test registry-dry-run check check-all clean image-name release-image package-name tool-version

help:
	@printf '%s\n' 'Select MODULE=kira/qc (default), kira/scg or kira/bt' \
	  'doctor              Show installed tools' \
	  'lint / format       Check or format Nextflow sources' \
	  'validate            Validate MODULE (default kira/qc)' \
	  'test                Run nf-test against the real executable' \
	  'test-integration    Compare with the CLI and check resume and failures' \
	  'test-examples       Check local publication examples' \
	  'check               Run local checks including the registry dry run' \
	  'container-build     Build the local image' \
	  'container-test      Run the selected examples in Docker' \
	  'registry-dry-run    Validate publication without uploading' \
	  'check-all           Check all modules' \
	  'clean               Remove generated logs only, retaining resume data'

doctor:
	@java -version
	@nextflow -version
	@python3 --version
	@$(TOOL) --version
	@nf-test version
	@command -v docker >/dev/null && docker --version || echo 'Docker unavailable (optional)'

lint:
	nextflow lint modules examples tests/modules nextflow.config

format:
	nextflow lint -format modules examples tests/modules nextflow.config

validate:
	nextflow module validate "$(MODULE)"

registry-dry-run:
	nextflow module publish "$(MODULE)" -dry-run

test:
	@test "$$($(TOOL) --version)" = '$(TOOL) $(VERSION)'
	NXF_OFFLINE=true nf-test test tests/modules/$(MODULE)

test-integration:
	python3 $(INTEGRATION)

test-examples:
	python3 $(EXAMPLES)

container-build:
	docker build -t $(IMAGE) containers/$(PACKAGE)

container-test:
	@test "$$(docker run --rm $(IMAGE) $(TOOL) --version)" = '$(TOOL) $(VERSION)'
	python3 $(EXAMPLES) --docker

check: lint validate test test-integration test-examples registry-dry-run

check-all:
	$(MAKE) check MODULE=kira/qc
	$(MAKE) check MODULE=kira/scg
	$(MAKE) check MODULE=kira/bt

image-name:
	@echo '$(IMAGE)'

release-image:
	@echo '$(RELEASE_IMAGE)'

package-name:
	@echo '$(PACKAGE)'

tool-version:
	@echo '$(TOOL) $(VERSION)'

clean:
	@rm -f .nextflow.log .nf-test.log .nextflow.log.[0-9]

MODULE ?= kira/qc
IMAGE_VARIANT :=
IMAGE_BUILD := 1
ifeq ($(MODULE),kira/qc)
TOOL := kira-qc
IMAGE_REPOSITORY := kira-qc-nextflow
VERSION := 0.5.1
INTEGRATION := tests/integration.py
EXAMPLES := tests/examples.py
else ifeq ($(MODULE),kira/scg)
TOOL := kira-scg
IMAGE_REPOSITORY := kira-scg-nextflow
VERSION := 0.5.2
INTEGRATION := tests/scg.py
EXAMPLES := tests/scg.py --examples
else ifeq ($(MODULE),kira/bt)
TOOL := kira-bt
PACKAGE := kira-bio-tools
IMAGE_REPOSITORY := kira-bio-tools-nextflow
VERSION := 0.12.2
INTEGRATION := tests/bt.py
EXAMPLES := tests/bt.py --examples
else ifeq ($(MODULE),kira/ls-aligner)
TOOL := kira_ls_aligner
PACKAGE := kira-ls-aligner
IMAGE_REPOSITORY := kira-ls-aligner-nextflow
VERSION_NAME := kira-ls-aligner
VERSION := 0.10.1
INTEGRATION := tests/ls_aligner.py
EXAMPLES := tests/ls_aligner.py --examples
else ifeq ($(MODULE),kira/bam)
TOOL := kira-bam
IMAGE_REPOSITORY := kira-bam-nextflow
VERSION := 0.6.3
INTEGRATION := tests/bam.py
EXAMPLES := tests/bam.py --examples
else ifeq ($(MODULE),kira/intervals)
TOOL := kira-intervals
IMAGE_REPOSITORY := kira-intervals-nextflow
VERSION := 0.1.0
IMAGE_VARIANT := -full
IMAGE_BUILD := 2
INTEGRATION := tests/intervals.py
EXAMPLES := tests/intervals.py --examples
else ifeq ($(MODULE),kira/pairs)
TOOL := kira-pairs
IMAGE_REPOSITORY := kira-pairs-nextflow
VERSION := 0.2.0
INTEGRATION := tests/pairs.py
EXAMPLES := tests/pairs.py --examples
else ifeq ($(MODULE),kira/bm)
TOOL := kira-bm
PACKAGE := kira-biodata-manager
IMAGE_REPOSITORY := kira-biodata-manager-nextflow
VERSION := 0.4.0
INTEGRATION := tests/bm.py
EXAMPLES := tests/bm.py --examples
else ifeq ($(MODULE),kira/cluster)
TOOL := kira-cluster
IMAGE_REPOSITORY := kira-cluster-nextflow
VERSION := 0.3.0
INTEGRATION := tests/cluster.py
EXAMPLES := tests/cluster.py --examples
else
$(error Unsupported MODULE, choose kira/qc, kira/scg, kira/bt, kira/ls-aligner, kira/bam, kira/intervals, kira/pairs, kira/bm or kira/cluster)
endif
PACKAGE ?= $(TOOL)
VERSION_NAME ?= $(TOOL)
IMAGE_REPOSITORY ?= $(PACKAGE)
IMAGE := $(IMAGE_REPOSITORY):$(VERSION)$(IMAGE_VARIANT)-local
RELEASE_IMAGE := ghcr.io/aryaskov/$(IMAGE_REPOSITORY):$(VERSION)-$(IMAGE_BUILD)
export NXF_DISABLE_CHECK_LATEST := true
export NFT_JAVA_ARGS ?= -Xmx512m
export PATH := $(CURDIR)/.tools/bin:$(PATH)

.PHONY: help doctor lint format validate test test-integration test-examples test-ls-solid test-ls-bam test-release test-launcher test-launcher-docker test-launcher-release registry-workflow-check test-registry-workflows build-launcher-images test-subworkflows test-subworkflows-docker container-build container-test registry-dry-run check check-all clean image-name release-image package-name tool-name tool-version

help:
	@printf '%s\n' 'Select MODULE=kira/qc (default), kira/scg, kira/bt, kira/ls-aligner, kira/bam, kira/intervals, kira/pairs, kira/bm or kira/cluster' \
	  'doctor              Show installed tools' \
	  'lint / format       Check or format Nextflow sources' \
	  'validate            Validate MODULE (default kira/qc)' \
	  'test                Run nf-test against the real executable' \
	  'test-integration    Compare with the CLI and check resume and failures' \
	  'test-examples       Check local publication examples' \
	  'test-ls-solid       Pass the aligner index to SOLID (requires both tools)' \
	  'test-ls-bam         Process aligner output with kira-bam (requires both tools)' \
	  'check               Run local checks including the registry dry run' \
	  'test-release        Check manifest and image selections without pulling' \
	  'build-launcher-images  Build the seven local workflow images' \
	  'test-launcher       Check the CSV and JSON entry point' \
	  'test-launcher-docker  Run all four workflows with local Docker images' \
	  'test-launcher-release  Run all four workflows with GHCR images' \
	  'registry-workflow-check  Check generated Registry workflows and publication dry runs' \
	  'test-registry-workflows  Run public Registry workflows with GHCR images' \
	  'test-subworkflows  Check all four multi-tool workflows' \
	  'test-subworkflows-docker  Check import and Hi-C in Docker' \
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
	nextflow lint main.nf workflows modules subworkflows examples tests/modules tests/subworkflows nextflow.config

format:
	nextflow lint -format main.nf workflows modules subworkflows examples tests/modules tests/subworkflows nextflow.config
	python3 scripts/generate_registry_workflows.py

validate:
	nextflow module validate "$(MODULE)"

registry-dry-run:
	nextflow module publish "$(MODULE)" -dry-run

test:
	@test "$$($(TOOL) --version)" = '$(VERSION_NAME) $(VERSION)'
	NXF_OFFLINE=true nf-test test tests/modules/$(MODULE)

test-integration:
	python3 $(INTEGRATION)

test-examples:
	python3 $(EXAMPLES)

test-ls-solid:
	python3 tests/ls_aligner.py --solid

test-ls-bam:
	python3 tests/bam.py --aligner

test-release:
	python3 tests/release.py

build-launcher-images:
	@set -e; for module in qc bt ls-aligner bam intervals pairs bm; do \
	  $(MAKE) container-build MODULE=kira/$$module; \
	done

test-launcher:
	python3 tests/launcher.py

test-launcher-docker:
	python3 tests/launcher.py --profile docker_local

test-launcher-release:
	python3 tests/launcher.py --profile docker

registry-workflow-check:
	python3 scripts/generate_registry_workflows.py --check
	@set -e; for module in variant-analysis alignment-qc hic data-import; do \
	  nextflow module validate "kira/$$module"; \
	  nextflow module publish "kira/$$module" -dry-run; \
	done

test-registry-workflows:
	python3 tests/launcher.py --registry

test-subworkflows:
	python3 tests/subworkflows.py

test-subworkflows-docker:
	python3 tests/subworkflows.py --docker

container-build:
	docker build -t $(IMAGE) containers/$(PACKAGE)

container-test:
	@test "$$(docker run --rm $(IMAGE) $(TOOL) --version)" = '$(VERSION_NAME) $(VERSION)'
	python3 $(EXAMPLES) --docker

check: lint validate test test-integration test-examples registry-dry-run

check-all:
	$(MAKE) test-release
	$(MAKE) check MODULE=kira/qc
	$(MAKE) check MODULE=kira/scg
	$(MAKE) check MODULE=kira/bt
	$(MAKE) check MODULE=kira/ls-aligner
	$(MAKE) check MODULE=kira/bam
	$(MAKE) check MODULE=kira/intervals
	$(MAKE) check MODULE=kira/pairs
	$(MAKE) check MODULE=kira/bm
	$(MAKE) check MODULE=kira/cluster
	$(MAKE) test-ls-solid
	$(MAKE) test-ls-bam
	$(MAKE) test-subworkflows
	$(MAKE) test-launcher

image-name:
	@echo '$(IMAGE)'

release-image:
	@echo '$(RELEASE_IMAGE)'

package-name:
	@echo '$(PACKAGE)'

tool-name:
	@echo '$(TOOL)'

tool-version:
	@echo '$(VERSION_NAME) $(VERSION)'

clean:
	@rm -f .nextflow.log .nf-test.log .nextflow.log.[0-9]

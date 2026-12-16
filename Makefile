MODULE ?= kira/qc
IMAGE := kira-qc:0.5.0-local
export NXF_DISABLE_CHECK_LATEST := true
export NFT_JAVA_ARGS ?= -Xmx512m
export PATH := $(CURDIR)/.tools/bin:$(PATH)

.PHONY: help doctor lint format validate test test-integration test-examples container-build container-test registry-dry-run check clean

help:
	@printf '%s\n' 'doctor              Show installed tools' \
	  'lint / format       Check or format Nextflow sources' \
	  'validate            Validate MODULE (default kira/qc)' \
	  'test                Run nf-test against the real executable' \
	  'test-integration    Compare with the CLI and check resume and failures' \
	  'test-examples       Check the four local publication examples' \
	  'check               Run all local checks including the registry dry run' \
	  'container-build     Build the local image' \
	  'container-test      Run the paired example in Docker' \
	  'registry-dry-run    Validate publication without uploading' \
	  'clean               Remove generated logs only, retaining resume data'

doctor:
	@java -version
	@nextflow -version
	@python3 --version
	@kira-qc --version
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
	@test "$$(kira-qc --version)" = 'kira-qc 0.5.0'
	NXF_OFFLINE=true nf-test test tests/modules/$(MODULE)

test-integration:
	python3 tests/integration.py

test-examples:
	python3 tests/examples.py

container-build:
	docker build -t $(IMAGE) containers/kira-qc

container-test:
	@test "$$(docker run --rm $(IMAGE) kira-qc --version)" = 'kira-qc 0.5.0'
	python3 tests/examples.py --docker

check: lint validate test test-integration test-examples registry-dry-run

clean:
	@rm -f .nextflow.log .nf-test.log .nextflow.log.[0-9]

LIBRELANE_IMAGE ?= hpretl/iic-osic-tools:latest
PROJECT_ROOT := $(abspath ..)

.PHONY: harden harden-librelane

harden:
	$(MAKE) harden-librelane

harden-librelane:
	docker run --rm -it \
		-v "$(PROJECT_ROOT):/project" \
		-w /project \
		--entrypoint /bin/bash \
		$(LIBRELANE_IMAGE) \
		-lc 'librelane --manual-pdk --pdk-root /foss/pdks -p sky130A -s sky130_fd_sc_hd /project/asic/config.json'

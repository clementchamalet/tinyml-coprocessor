PROJECT_ROOT := $(abspath ..)
YOSYS ?= yosys
NEXTPNR ?= nextpnr-himbaechel
GOWIN_PACK ?= gowin_pack
TOP ?= top_tang_nano9k
BUILD_DIR ?= build
DEVICE ?= GW1NR-LV9QN88PC6/I5
FAMILY ?= GW1N-9C
CST ?= tangnano9k.cst
JSON := $(BUILD_DIR)/top_tang_nano9k.json
ROUTED_JSON := $(BUILD_DIR)/top_tang_nano9k_routed.json
BITSTREAM := tinyml_tangnano9k.fs

RTL := $(PROJECT_ROOT)/rtl/mac_unit.v \
       $(PROJECT_ROOT)/rtl/memory_buffers.v \
       $(PROJECT_ROOT)/rtl/compute_core.v \
       $(PROJECT_ROOT)/rtl/bus_interface.v \
       $(PROJECT_ROOT)/rtl/top_coprocessor.v \
       $(PROJECT_ROOT)/rtl/top_tiny_tapeout.v \
       $(PROJECT_ROOT)/rtl/spi_mmio_bridge.v top_tang_nano9k.v

.PHONY: check synth pnr pack bitstream
check:
	mkdir -p $(BUILD_DIR)
	$(YOSYS) -p "read_verilog -sv $(RTL); hierarchy -top $(TOP); proc; opt; check; stat" > $(BUILD_DIR)/yosys_check.log
	@tail -n 24 $(BUILD_DIR)/yosys_check.log

synth:
	mkdir -p $(BUILD_DIR)
	$(YOSYS) -p "read_verilog -sv $(RTL); synth_gowin -family gw1n -top $(TOP) -json $(JSON)" > $(BUILD_DIR)/yosys_gowin.log

pnr: synth
	$(NEXTPNR) --device $(DEVICE) --json $(JSON) --top $(TOP) \
		--vopt family=$(FAMILY) --vopt cst=$(CST) --freq 27 \
		--report $(BUILD_DIR)/nextpnr_report.json --write $(ROUTED_JSON)

pack: pnr
	$(GOWIN_PACK) -d $(FAMILY) -o $(BITSTREAM) $(ROUTED_JSON)

bitstream: pack

# The open-source flow uses Yosys + nextpnr-himbaechel + Apycula. Gowin EDA
# remains an alternative vendor flow for GUI-based programming/debugging.

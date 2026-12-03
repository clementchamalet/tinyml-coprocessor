TOPLEVEL_LANG = verilog
SIM ?= verilator

VERILOG_SOURCES = $(PWD)/../rtl/mac_unit.v \
                  $(PWD)/../rtl/memory_buffers.v \
                  $(PWD)/../rtl/compute_core.v \
                  $(PWD)/../rtl/bus_interface.v \
                  $(PWD)/../rtl/top_coprocessor.v \
                  $(PWD)/../rtl/top_tiny_tapeout.v \
                  $(PWD)/../rtl/spi_mmio_bridge.v \
                  $(PWD)/../fpga/top_tang_nano9k.v
TOPLEVEL ?= top_coprocessor
COCOTB_TEST_MODULES ?= test_coprocessor
GOLDEN_DIR ?= artifacts
export GOLDEN_DIR

COMPILE_ARGS += --language 1800-2012 --top-module $(TOPLEVEL)
EXTRA_ARGS += --trace

include $(shell cocotb-config --makefiles)/Makefile.sim

# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# sophgo-isp-tool
#
################################################################################

# The daemon lives in the isp repository, which sophgo-mpi already fetches.
# Keep the commit equal to SOPHGO_MPI_ISP_VERSION (this file is read before
# sophgo-mpi.mk, so the variable cannot be used here); the download is then
# the same file in the same directory.
SOPHGO_ISP_TOOL_VERSION = 7af7cb69fec353b92a8b94dcb4f802ee6da73890
SOPHGO_ISP_TOOL_SITE = $(call github,sophgo,isp,$(SOPHGO_ISP_TOOL_VERSION))
SOPHGO_ISP_TOOL_SOURCE = sophgo-isp-$(SOPHGO_ISP_TOOL_VERSION).tar.gz
SOPHGO_ISP_TOOL_DL_SUBDIR = sophgo-mpi
SOPHGO_ISP_TOOL_LICENSE = unclear (Sophgo/Cvitek copyright notices, no licence file)
SOPHGO_ISP_TOOL_REDISTRIBUTE = NO
SOPHGO_ISP_TOOL_DEPENDENCIES = sophgo-mpi sophgo-rtsp live555

SOPHGO_ISP_TOOL_CHIP = $(call qstrip,$(BR2_PACKAGE_SOPHGO_OSDRV_CHIP))
SOPHGO_ISP_TOOL_CHIP_U = $(call UPPERCASE,$(SOPHGO_ISP_TOOL_CHIP))
SOPHGO_ISP_TOOL_SRC = $(@D)/cv181x/isp-tool-daemon/isp_daemon_tool

# The vendor Makefile insists on the NPU runtime, audio and a packed copy of
# the RTSP build, none of which the three source files use; they are compiled
# here directly. The ini parser and the sensor table come from cvi_mpi as
# source, the JSON library as the object archive the vendor ships.
SOPHGO_ISP_TOOL_CFLAGS = $(TARGET_CFLAGS) -Os -w \
	-DSTREAM_TYPE=2 \
	-D__$(SOPHGO_ISP_TOOL_CHIP_U)__ -D$(SOPHGO_ISP_TOOL_CHIP_U) -DARCH_$(SOPHGO_ISP_TOOL_CHIP_U) \
	$(foreach s,$(call qstrip,$(BR2_PACKAGE_SOPHGO_MPI_SENSORS)),-DSENSOR_$(call UPPERCASE,$(s))) \
	-I$(SOPHGO_ISP_TOOL_SRC)/include \
	-I$(@D)/cv181x/isp-daemon2/inc -I$(@D)/common/raw_dump/inc \
	-I$(SOPHGO_MPI_DIR)/include -I$(SOPHGO_MPI_DIR)/include/linux \
	-I$(@D)/include/$(SOPHGO_ISP_TOOL_CHIP) \
	-I$(SOPHGO_MPI_DIR)/sample -I$(SOPHGO_MPI_DIR)/sample/common \
	-I$(SOPHGO_MPI_DIR)/component/panel/$(SOPHGO_ISP_TOOL_CHIP) \
	-I$(SOPHGO_MPI_DIR)/component/isp/common \
	-I$(SOPHGO_MPI_DIR)/3rdparty/inih \
	-I$(STAGING_DIR)/usr/include/cvi_rtsp -I$(STAGING_DIR)/usr/include/cvi_rtsp_service

SOPHGO_ISP_TOOL_LIBS = \
	-lcvi_rtsp_service -lcvi_rtsp -lcvi_ispd2 -lraw_dump \
	`$(PKG_CONFIG_HOST_BINARY) --libs cvi_mpi` \
	$(SOPHGO_MPI_DIR)/modules/bin/prebuilt/riscv64-unknown-linux-musl/libcvi_json-c.a \
	-lliveMedia -lgroupsock -lBasicUsageEnvironment -lUsageEnvironment \
	-ldl -lpthread -lm

define SOPHGO_ISP_TOOL_BUILD_CMDS
	mkdir -p $(@D)/obj
	$(foreach f,main cvi_streamer,\
		$(TARGET_CXX) $(SOPHGO_ISP_TOOL_CFLAGS) -fno-use-cxa-atexit \
			-c $(SOPHGO_ISP_TOOL_SRC)/src/$(f).cpp -o $(@D)/obj/$(f).o
	)
	$(TARGET_CC) $(SOPHGO_ISP_TOOL_CFLAGS) -c $(SOPHGO_ISP_TOOL_SRC)/src/stream_porting.c -o $(@D)/obj/stream_porting.o
	$(TARGET_CC) $(SOPHGO_ISP_TOOL_CFLAGS) -c $(SOPHGO_MPI_DIR)/3rdparty/inih/ini.c -o $(@D)/obj/ini.o
	$(TARGET_CC) $(SOPHGO_ISP_TOOL_CFLAGS) -c $(SOPHGO_MPI_DIR)/component/isp/common/sensor_list.c -o $(@D)/obj/sensor_list.o
	$(TARGET_CXX) $(TARGET_LDFLAGS) -o $(@D)/isp_tool_daemon $(@D)/obj/*.o $(SOPHGO_ISP_TOOL_LIBS)
endef

# The vendor's settings files as they come, except that config.ini points at
# the sensor settings file beside it (as the vendor's own packaging does).
# That file describes the board's wiring and comes from the board directory.
SOPHGO_ISP_TOOL_SETTINGS = config.ini cfg_64M.json vc_param_64M.json replay.json
SOPHGO_ISP_TOOL_SENSOR_CFG = $(call qstrip,$(BR2_ODIN_BOARD_DIR))/video/sensor_cfg.ini

define SOPHGO_ISP_TOOL_INSTALL_TARGET_CMDS
	$(INSTALL) -D -m 0755 $(@D)/isp_tool_daemon $(TARGET_DIR)/usr/bin/isp_tool_daemon
	$(INSTALL) -D -m 0755 $(SOPHGO_ISP_TOOL_PKGDIR)/isp-tool $(TARGET_DIR)/usr/bin/isp-tool
	$(SED) 's/@CHIP@/$(SOPHGO_ISP_TOOL_CHIP)/' $(TARGET_DIR)/usr/bin/isp-tool
	$(foreach f,$(SOPHGO_ISP_TOOL_SETTINGS),\
		$(INSTALL) -D -m 0644 $(@D)/cv181x/isp-tool-daemon/$(f) \
			$(TARGET_DIR)/usr/share/isp-tool/$(f)
	)
	$(SED) 's/isEnableSetSnsCfgPath = 0/isEnableSetSnsCfgPath = 1/' \
		$(TARGET_DIR)/usr/share/isp-tool/config.ini
	$(INSTALL) -D -m 0644 $(SOPHGO_ISP_TOOL_SENSOR_CFG) \
		$(TARGET_DIR)/usr/share/isp-tool/sensor_cfg.ini
endef

$(eval $(generic-package))

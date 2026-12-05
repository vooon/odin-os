# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# sophgo-mpi
#
################################################################################

# Three repositories of Sophgo's SDK, all on branch sg200x-dev, laid out the
# way their manifest (sophgo/sophpi, scripts/subtree.xml) does: isp inside
# cvi_mpi at modules/isp, SensorSupportList at component/isp.
SOPHGO_MPI_VERSION = 923e41a3e1801573c74c27d9717f7eaf24babfa2
SOPHGO_MPI_ISP_VERSION = 7af7cb69fec353b92a8b94dcb4f802ee6da73890
SOPHGO_MPI_SENSOR_VERSION = b77f304241ed7ec920eeca3fe9a3c0ffd59009a0
SOPHGO_MPI_SITE = $(call github,sophgo,cvi_mpi,$(SOPHGO_MPI_VERSION))
SOPHGO_MPI_ISP_SOURCE = sophgo-isp-$(SOPHGO_MPI_ISP_VERSION).tar.gz
SOPHGO_MPI_SENSOR_SOURCE = sophgo-sensors-$(SOPHGO_MPI_SENSOR_VERSION).tar.gz
SOPHGO_MPI_EXTRA_DOWNLOADS = \
	$(call github,sophgo,isp,$(SOPHGO_MPI_ISP_VERSION))/$(SOPHGO_MPI_ISP_SOURCE) \
	$(call github,sophgo,SensorSupportList,$(SOPHGO_MPI_SENSOR_VERSION))/$(SOPHGO_MPI_SENSOR_SOURCE)
# Sensor tuning files exist only in Milk-V's SDK.
SOPHGO_MPI_MILKV_SDK_VERSION = 5b1a8a0bd87bed8eec38b1670c790a4041c50155
SOPHGO_MPI_TUNING = $(call qstrip,$(BR2_PACKAGE_SOPHGO_MPI_TUNING))
ifneq ($(SOPHGO_MPI_TUNING),)
SOPHGO_MPI_EXTRA_DOWNLOADS += \
	https://raw.githubusercontent.com/milkv-duo/duo-buildroot-sdk/$(SOPHGO_MPI_MILKV_SDK_VERSION)/device/common/overlay/mnt/cfg/param/$(SOPHGO_MPI_TUNING)
define SOPHGO_MPI_INSTALL_TUNING
	$(INSTALL) -D -m 0644 $(SOPHGO_MPI_DL_DIR)/$(SOPHGO_MPI_TUNING) \
		$(TARGET_DIR)/usr/share/sophgo-mpi/$(SOPHGO_MPI_TUNING)
	mkdir -p $(TARGET_DIR)/mnt/cfg/param
	ln -sf /usr/share/sophgo-mpi/$(SOPHGO_MPI_TUNING) $(TARGET_DIR)/mnt/cfg/param/cvi_sdr_bin
endef
SOPHGO_MPI_POST_INSTALL_TARGET_HOOKS += SOPHGO_MPI_INSTALL_TUNING
endif

SOPHGO_MPI_LICENSE = unclear (sources carry Sophgo/Cvitek copyright notices, no licence file), \
	proprietary object files (ISP algorithms)
SOPHGO_MPI_REDISTRIBUTE = NO
SOPHGO_MPI_DEPENDENCIES = linux sophgo-osdrv
SOPHGO_MPI_INSTALL_STAGING = YES

define SOPHGO_MPI_EXTRACT_ISP_AND_SENSORS
	mkdir -p $(@D)/modules/isp $(@D)/component/isp
	$(call suitable-extractor,$(SOPHGO_MPI_ISP_SOURCE)) $(SOPHGO_MPI_DL_DIR)/$(SOPHGO_MPI_ISP_SOURCE) | \
		$(TAR) --strip-components=1 -C $(@D)/modules/isp $(TAR_OPTIONS) -
	$(call suitable-extractor,$(SOPHGO_MPI_SENSOR_SOURCE)) $(SOPHGO_MPI_DL_DIR)/$(SOPHGO_MPI_SENSOR_SOURCE) | \
		$(TAR) --strip-components=1 -C $(@D)/component/isp $(TAR_OPTIONS) -
endef
SOPHGO_MPI_POST_EXTRACT_HOOKS += SOPHGO_MPI_EXTRACT_ISP_AND_SENSORS

SOPHGO_MPI_CHIP = $(call qstrip,$(BR2_PACKAGE_SOPHGO_OSDRV_CHIP))
SOPHGO_MPI_SENSORS = $(call qstrip,$(BR2_PACKAGE_SOPHGO_MPI_SENSORS))

# TARGET_MACHINE is what the vendor compiler reports; the Makefiles use it to
# pick the prebuilt ISP algorithm objects (obj/*.<machine>.<chip>.o).
ifeq ($(BR2_aarch64),y)
SOPHGO_MPI_MACHINE = aarch64-linux-gnu
# The vendor Makefiles link the libraries with ld directly, so libgcc's
# helpers for atomic operations are not found. Have them inline; the A53
# has no LSE instructions to choose at run time anyway.
SOPHGO_MPI_ARCH_CFLAGS = -mno-outline-atomics

# Sophgo's ARM64 objects were compiled against glibc. The closed ISP objects
# use nothing musl lacks; the JSON archive calls strdup() by glibc's internal
# name, which is renamed here.
define SOPHGO_MPI_FIX_ARM64_PREBUILT
	$(TARGET_OBJCOPY) --redefine-sym __strdup=strdup \
		$(@D)/modules/bin/prebuilt/$(SOPHGO_MPI_MACHINE)/libcvi_json-c.a
endef
SOPHGO_MPI_POST_PATCH_HOOKS += SOPHGO_MPI_FIX_ARM64_PREBUILT
else
SOPHGO_MPI_MACHINE = riscv64-unknown-linux-musl
endif
# OPT_LEVEL replaces flags that only the vendor compiler understands; -Os is
# the vendor's level for RISC-V. The vendor builds with -Werror, which this
# code does not pass under Buildroot's compiler wrapper (hardening flags
# change what GCC 16 can see: string truncation, and bounds warnings on
# paths where a lookup returns NULL). WARNING_LEVEL without -Werror keeps
# the warnings in the log; the two real bugs found this way are fixed by the
# patches.
SOPHGO_MPI_MAKE_OPTS = \
	CHIP_ARCH=$(call UPPERCASE,$(SOPHGO_MPI_CHIP)) \
	CROSS_COMPILE=$(TARGET_CROSS) \
	TARGET_MACHINE=$(SOPHGO_MPI_MACHINE) \
	OPT_LEVEL="-Os $(TARGET_OPTIMIZATION) $(SOPHGO_MPI_ARCH_CFLAGS)" \
	WARNING_LEVEL="-Wall -Wextra" \
	OSDRV_PATH=$(SOPHGO_OSDRV_DIR) \
	KERNEL_PATH=$(LINUX_DIR)

# In build order. isp_algo and algo only link the prebuilt objects.
SOPHGO_MPI_MODULES = sys bin vi vo vpss rgn gdc venc vdec misc \
	isp/cv181x/isp_algo isp/algo isp/cv181x/isp isp/cv181x/isp_bin

SOPHGO_MPI_LIBS = sys cvi_bin cvi_bin_isp vi vo vpss rgn gdc venc vdec misc \
	isp isp_algo ae awb af

# The tuning tool's libraries. libcvi_ispd2 is left in its own build directory
# by the vendor Makefile.
ifeq ($(BR2_PACKAGE_SOPHGO_MPI_TOOL_LIBS),y)
SOPHGO_MPI_MODULES += isp/cv181x/isp-daemon2 isp/common/raw_dump
SOPHGO_MPI_LIBS += raw_dump cvi_ispd2
define SOPHGO_MPI_COLLECT_TOOL_LIBS
	cp $(@D)/modules/isp/cv181x/isp-daemon2/build/libcvi_ispd2.so $(@D)/lib/
endef
SOPHGO_MPI_POST_BUILD_HOOKS += SOPHGO_MPI_COLLECT_TOOL_LIBS

# libcvi_ispd2 carries a description of every tunable parameter, which the PC
# tool fetches to build its screens. The vendor generates it from the headers
# with a script that calls git, zip and xxd; the same steps are done here.
# SOPHGO_MPI_ISP_DATE is the date of the pinned isp commit.
SOPHGO_MPI_ISP_DATE = 20261106
SOPHGO_MPI_DEPENDENCIES += host-python3 host-python-jinja2
SOPHGO_MPI_TOOLJSON_DIR = $(@D)/modules/isp/common/toolJsonGenerator
SOPHGO_MPI_TOOLJSON_ID = (,$(shell echo $(SOPHGO_MPI_ISP_VERSION) | cut -c1-7))
define SOPHGO_MPI_GEN_TOOL_DEFINITION
	$(SED) 's/"FULL_NAME": ""/"FULL_NAME": "$(SOPHGO_MPI_CHIP)"/' \
		-e 's/"CODE_NAME": ""/"CODE_NAME": "$(SOPHGO_MPI_CHIP)"/' \
		-e 's/"SDK_VERSION": ""/"SDK_VERSION": "$(SOPHGO_MPI_ISP_DATE)"/' \
		-e 's/"GENERATOR_VERSION": ""/"GENERATOR_VERSION": "$(SOPHGO_MPI_TOOLJSON_ID)"/' \
		-e 's/"ISP_VERSION": ""/"ISP_VERSION": "$(SOPHGO_MPI_TOOLJSON_ID)"/' \
		-e 's/"ISP_BRANCH": ""/"ISP_BRANCH": "v4.1.0"/' \
		$(SOPHGO_MPI_TOOLJSON_DIR)/device.json
	cd $(SOPHGO_MPI_TOOLJSON_DIR) && $(HOST_DIR)/bin/python3 hFile2json.py \
		$(SOPHGO_MPI_CHIP)/level.json $(SOPHGO_MPI_CHIP)/layout.json \
		../../$(SOPHGO_MPI_CHIP)/isp-daemon2/rpc.json \
		../../include/$(SOPHGO_MPI_CHIP)/cvi_comm_isp.h \
		../../include/$(SOPHGO_MPI_CHIP)/cvi_comm_3a.h \
		$(@D)/include/linux/cvi_comm_video.h \
		$(@D)/include/linux/cvi_comm_vi.h \
		$(@D)/include/linux/cvi_comm_vpss.h \
		$(@D)/include/cvi_comm_sns.h \
		$(@D)/include/linux/cvi_$(SOPHGO_MPI_CHIP)_defines.h > /dev/null
	$(HOST_DIR)/bin/python3 $(SOPHGO_MPI_PKGDIR)/embed-tool-definition.py \
		$(SOPHGO_MPI_TOOLJSON_DIR)/pqtool_definition.json \
		$(@D)/modules/isp/cv181x/isp-daemon2/src/cvi_pqtool_json.h
endef
SOPHGO_MPI_PRE_BUILD_HOOKS += SOPHGO_MPI_GEN_TOOL_DEFINITION
endif

SOPHGO_MPI_INCLUDES = \
	-I$(@D)/include -I$(@D)/include/linux \
	-I$(@D)/modules/isp/include/$(SOPHGO_MPI_CHIP) \
	-I$(@D)/component/isp/common

# libsns_<model>.so from sensor/<chip>/<vendor>_<model>/*.c
define SOPHGO_MPI_BUILD_SENSOR
	mkdir -p $(@D)/sns-obj/$(1)
	$(foreach f,$(wildcard $(@D)/component/isp/sensor/$(SOPHGO_MPI_CHIP)/$(1)/*.c),\
		$(TARGET_CC) $(TARGET_CFLAGS) -Os -fPIC -w $(SOPHGO_MPI_INCLUDES) \
			-I$(@D)/component/isp/sensor/$(SOPHGO_MPI_CHIP)/$(1) \
			-c $(f) -o $(@D)/sns-obj/$(1)/$(notdir $(f:.c=.o))
	)
	$(TARGET_CC) -shared $(TARGET_LDFLAGS) -o $(@D)/lib/libsns_$(lastword $(subst _, ,$(1))).so \
		$(@D)/sns-obj/$(1)/*.o
endef

define SOPHGO_MPI_BUILD_CMDS
	$(TARGET_MAKE_ENV) $(MAKE1) -C $(@D) $(SOPHGO_MPI_MAKE_OPTS) prepare
	$(foreach m,$(SOPHGO_MPI_MODULES),\
		$(TARGET_MAKE_ENV) $(MAKE1) -C $(@D)/modules/$(m) $(SOPHGO_MPI_MAKE_OPTS) all
	)
	$(foreach s,$(SOPHGO_MPI_SENSORS),$(call SOPHGO_MPI_BUILD_SENSOR,$(s)))
endef

define SOPHGO_MPI_INSTALL_LIBS
	$(foreach l,$(SOPHGO_MPI_LIBS),\
		$(INSTALL) -D -m 0755 $(@D)/lib/lib$(l).so $(1)/usr/lib/lib$(l).so
	)
	$(foreach s,$(SOPHGO_MPI_SENSORS),\
		$(INSTALL) -D -m 0755 $(@D)/lib/libsns_$(lastword $(subst _, ,$(s))).so \
			$(1)/usr/lib/libsns_$(lastword $(subst _, ,$(s))).so
	)
endef

define SOPHGO_MPI_INSTALL_TARGET_CMDS
	$(call SOPHGO_MPI_INSTALL_LIBS,$(TARGET_DIR))
endef

# The vendor headers include each other both as "cvi_x.h" and as
# <linux/cvi_x.h>, so they keep their own directory and do not mix with the
# kernel's linux/ headers.
define SOPHGO_MPI_INSTALL_STAGING_CMDS
	$(call SOPHGO_MPI_INSTALL_LIBS,$(STAGING_DIR))
	rm -rf $(STAGING_DIR)/usr/include/cvi_mpi
	mkdir -p $(STAGING_DIR)/usr/include/cvi_mpi/isp
	cp -a $(@D)/include/*.h $(@D)/include/linux $(STAGING_DIR)/usr/include/cvi_mpi/
	cp -a $(@D)/modules/isp/include/$(SOPHGO_MPI_CHIP)/*.h $(STAGING_DIR)/usr/include/cvi_mpi/isp/
	cp -a $(@D)/component/isp/common/sensor_list.h $(STAGING_DIR)/usr/include/cvi_mpi/
	sed -e 's|@CHIP@|$(call UPPERCASE,$(SOPHGO_MPI_CHIP))|g' \
		-e 's|@SENSORS@|$(foreach s,$(SOPHGO_MPI_SENSORS),-lsns_$(lastword $(subst _, ,$(s))))|' \
		$(SOPHGO_MPI_PKGDIR)/cvi_mpi.pc.in > $(STAGING_DIR)/usr/lib/pkgconfig/cvi_mpi.pc
endef

$(eval $(generic-package))

# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# sophgo-rtsp
#
################################################################################

# Branch sg200x-dev.
SOPHGO_RTSP_VERSION = 58c825fa538731e7c230a1379afd2f33cf74592c
SOPHGO_RTSP_SITE = $(call github,sophgo,cvi_rtsp,$(SOPHGO_RTSP_VERSION))
SOPHGO_RTSP_LICENSE = unclear (no licence file), MIT (bundled nlohmann/json)
SOPHGO_RTSP_REDISTRIBUTE = NO
SOPHGO_RTSP_DEPENDENCIES = live555 sophgo-mpi
SOPHGO_RTSP_INSTALL_STAGING = YES

# The service declares pointers to functions of Sophgo's AI library, which it
# loads with dlopen() if present. Only the type declarations are needed to
# compile: six headers of sophgo/tdl_sdk (a 170 MB repository), branch master.
SOPHGO_RTSP_TDL_VERSION = e7a1ca4cda0714d53dd3a8398a4f6ad6dd61d073
SOPHGO_RTSP_TDL_URL = https://raw.githubusercontent.com/sophgo/tdl_sdk/$(SOPHGO_RTSP_TDL_VERSION)/include
SOPHGO_RTSP_TDL_C_APIS = tdl_sdk.h tdl_types.h tdl_utils.h tdl_model_def.h tdl_object_def.h
SOPHGO_RTSP_EXTRA_DOWNLOADS = \
	$(addprefix $(SOPHGO_RTSP_TDL_URL)/c_apis/,$(SOPHGO_RTSP_TDL_C_APIS)) \
	$(SOPHGO_RTSP_TDL_URL)/nn/tdl_model_list.h

define SOPHGO_RTSP_PLACE_TDL_HEADERS
	mkdir -p $(@D)/tdl/c_apis $(@D)/tdl/nn
	$(foreach h,$(SOPHGO_RTSP_TDL_C_APIS),\
		cp $(SOPHGO_RTSP_DL_DIR)/$(h) $(@D)/tdl/c_apis/
	)
	cp $(SOPHGO_RTSP_DL_DIR)/tdl_model_list.h $(@D)/tdl/nn/
endef
SOPHGO_RTSP_POST_EXTRACT_HOOKS += SOPHGO_RTSP_PLACE_TDL_HEADERS

# The vendor builds with -Werror=all, which this code does not pass with a
# current compiler.
define SOPHGO_RTSP_NO_WERROR
	$(SED) 's/-Werror=all//' $(@D)/Makefile.inc
endef
SOPHGO_RTSP_POST_PATCH_HOOKS += SOPHGO_RTSP_NO_WERROR

SOPHGO_RTSP_CHIP = $(call qstrip,$(BR2_PACKAGE_SOPHGO_OSDRV_CHIP))
SOPHGO_RTSP_CHIP_U = $(call UPPERCASE,$(SOPHGO_RTSP_CHIP))

# The service compiles the vendor's sample helpers (sample/common of cvi_mpi)
# into itself. They are copied here so that nothing is written into the other
# package's tree; they need to know the sensors.
define SOPHGO_RTSP_COPY_SAMPLE_HELPERS
	rm -rf $(@D)/sample-common
	cp -a $(SOPHGO_MPI_DIR)/sample/common $(@D)/sample-common
endef
SOPHGO_RTSP_PRE_BUILD_HOOKS += SOPHGO_RTSP_COPY_SAMPLE_HELPERS
SOPHGO_RTSP_SENSOR_DEFS = $(foreach s,$(call qstrip,$(BR2_PACKAGE_SOPHGO_MPI_SENSORS)),-DSENSOR_$(call UPPERCASE,$(s)))

SOPHGO_RTSP_MW_INC = \
	-I$(SOPHGO_MPI_DIR)/include -I$(SOPHGO_MPI_DIR)/include/linux \
	-I$(SOPHGO_MPI_DIR)/modules/isp/include/$(SOPHGO_RTSP_CHIP) \
	-I$(SOPHGO_MPI_DIR)/component/panel/$(SOPHGO_RTSP_CHIP) \
	-I$(SOPHGO_MPI_DIR)/component/isp/common \
	-I$(@D)/sample-common -I$(SOPHGO_MPI_DIR)/3rdparty/inih

# SDK_VER selects vendor-compiler flags; any other value leaves them out.
# CFLAGS goes through the environment so that the Makefiles can append.
SOPHGO_RTSP_MAKE_ENV = $(TARGET_MAKE_ENV) \
	CFLAGS="$(TARGET_CFLAGS) -D__$(SOPHGO_RTSP_CHIP_U)__ -D$(SOPHGO_RTSP_CHIP_U) $(SOPHGO_RTSP_SENSOR_DEFS)"
SOPHGO_RTSP_MAKE_OPTS = \
	CC="$(TARGET_CC)" CXX="$(TARGET_CXX)" AR="$(TARGET_AR)" RANLIB="$(TARGET_RANLIB)" \
	CHIP_ARCH=$(SOPHGO_RTSP_CHIP_U) CVIARCH=$(SOPHGO_RTSP_CHIP_U) SDK_VER=odin \
	MW_DIR=$(SOPHGO_MPI_DIR) SAMPLE_COMMON_DIR=$(@D)/sample-common \
	MW_INC="$(SOPHGO_RTSP_MW_INC)" MW_LIB="" \
	ISP_INC="" KERNEL_INC="" SENSOR_LIST_INC="" \
	AISDK_INC="-I$(@D)/tdl" \
	LIVE555_DIR=$(STAGING_DIR)/usr \
	LIVE555_LIB="-lliveMedia -lgroupsock -lBasicUsageEnvironment -lUsageEnvironment"

define SOPHGO_RTSP_BUILD_CMDS
	$(SOPHGO_RTSP_MAKE_ENV) $(MAKE) -C $(@D)/src $(SOPHGO_RTSP_MAKE_OPTS) libcvi_rtsp.so
	$(SOPHGO_RTSP_MAKE_ENV) $(MAKE) -C $(@D)/service $(SOPHGO_RTSP_MAKE_OPTS) libcvi_rtsp_service.so
endef

define SOPHGO_RTSP_INSTALL_LIBS
	$(INSTALL) -D -m 0755 $(@D)/src/libcvi_rtsp.so $(1)/usr/lib/libcvi_rtsp.so
	$(INSTALL) -D -m 0755 $(@D)/service/libcvi_rtsp_service.so $(1)/usr/lib/libcvi_rtsp_service.so
endef

define SOPHGO_RTSP_INSTALL_STAGING_CMDS
	$(call SOPHGO_RTSP_INSTALL_LIBS,$(STAGING_DIR))
	cp -a $(@D)/include/cvi_rtsp $(@D)/include/cvi_rtsp_service $(STAGING_DIR)/usr/include/
endef

define SOPHGO_RTSP_INSTALL_TARGET_CMDS
	$(call SOPHGO_RTSP_INSTALL_LIBS,$(TARGET_DIR))
endef

$(eval $(generic-package))

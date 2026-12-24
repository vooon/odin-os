# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# sophgo-cviruntime
#
################################################################################

# Branch master of each repository.
SOPHGO_CVIRUNTIME_VERSION = cba032da44b61f2b711bfbd2da5c01f0f134f358
SOPHGO_CVIRUNTIME_SITE = $(call github,sophgo,cviruntime,$(SOPHGO_CVIRUNTIME_VERSION))
SOPHGO_CVIRUNTIME_LICENSE = unclear (no licence file), Apache-2.0 (flatbuffers)
SOPHGO_CVIRUNTIME_REDISTRIBUTE = NO
SOPHGO_CVIRUNTIME_INSTALL_STAGING = YES

# The runtime is built from four repositories: itself, the library that writes
# the unit's command buffers, the model file's schema, and Sophgo's copy of
# flatbuffers that the schema is compiled with (version 1.12 of 2020; the
# generated code and the headers must be of the same version, so Buildroot's
# flatbuffers is not used).
SOPHGO_CVIRUNTIME_CVIKERNEL_VERSION = d94f5d4f6f57b9d05099c9721845fb147fb8049d
SOPHGO_CVIRUNTIME_CVIBUILDER_VERSION = 4309f2a649fc7cfe7160389d52a81c469dbdd7bc
SOPHGO_CVIRUNTIME_FLATBUFFERS_VERSION = 6da1cf79d90eb242e7da5318241d42279a3df3ba
SOPHGO_CVIRUNTIME_DEPS = cvikernel cvibuilder flatbuffers
SOPHGO_CVIRUNTIME_DEP_VERSION = $(SOPHGO_CVIRUNTIME_$(call UPPERCASE,$(1))_VERSION)
SOPHGO_CVIRUNTIME_DEP_SOURCE = $(1)-$(call SOPHGO_CVIRUNTIME_DEP_VERSION,$(1)).tar.gz
SOPHGO_CVIRUNTIME_EXTRA_DOWNLOADS = $(foreach d,$(SOPHGO_CVIRUNTIME_DEPS),\
	https://github.com/sophgo/$(d)/archive/$(call SOPHGO_CVIRUNTIME_DEP_VERSION,$(d))/$(call SOPHGO_CVIRUNTIME_DEP_SOURCE,$(d)))

define SOPHGO_CVIRUNTIME_EXTRACT_DEPS
	$(foreach d,$(SOPHGO_CVIRUNTIME_DEPS),\
		mkdir -p $(@D)/deps/$(d)
		$(call suitable-extractor,$(call SOPHGO_CVIRUNTIME_DEP_SOURCE,$(d))) \
			$(SOPHGO_CVIRUNTIME_DL_DIR)/$(call SOPHGO_CVIRUNTIME_DEP_SOURCE,$(d)) | \
			$(TAR) --strip-components=1 -C $(@D)/deps/$(d) $(TAR_OPTIONS) -
	)
endef
SOPHGO_CVIRUNTIME_POST_EXTRACT_HOOKS += SOPHGO_CVIRUNTIME_EXTRACT_DEPS

# The four repositories have CMake files that expect to be built and installed
# one after another by the vendor's script. Makefile.build compiles the same
# sources with the same definitions in one step. (Its name must not end in
# .mk: external.mk includes every such file.) The vendor's -O3 is kept: layers
# the unit cannot run are computed on the processor by this code.
SOPHGO_CVIRUNTIME_MAKE = $(TARGET_MAKE_ENV) $(MAKE) -C $(@D) \
	-f $(SOPHGO_CVIRUNTIME_PKGDIR)/Makefile.build \
	CC="$(TARGET_CC)" CXX="$(TARGET_CXX)" AR="$(TARGET_AR)" \
	HOSTCXX="$(HOSTCXX)" \
	CFLAGS="$(TARGET_CFLAGS) -O3" CXXFLAGS="$(TARGET_CXXFLAGS) -O3" \
	LDFLAGS="$(TARGET_LDFLAGS)" \
	VERSION=$(SOPHGO_CVIRUNTIME_VERSION)

define SOPHGO_CVIRUNTIME_BUILD_CMDS
	$(SOPHGO_CVIRUNTIME_MAKE)
	$(if $(BR2_PACKAGE_SOPHGO_CVIRUNTIME_TEST),\
		$(TARGET_CC) $(TARGET_CFLAGS) -std=gnu11 -Wall -Wextra \
			-I$(@D)/include $(SOPHGO_CVIRUNTIME_PKGDIR)/src/npu_test.c \
			-o $(@D)/build/npu_test $(TARGET_LDFLAGS) \
			-L$(@D)/build/lib -lcviruntime -lcvikernel)
endef

SOPHGO_CVIRUNTIME_HEADERS = \
	cviruntime.h cviruntime_context.h cviruntime_extra.h cvitpu_debug.h \
	bmruntime.h bmruntime_bmkernel.h
SOPHGO_CVIRUNTIME_CXX_HEADERS = cpu_function.hpp neuron.hpp op_param.hpp

define SOPHGO_CVIRUNTIME_INSTALL_LIBS
	$(INSTALL) -D -m 0755 $(@D)/build/lib/libcvikernel.so $(1)/usr/lib/libcvikernel.so
	$(INSTALL) -D -m 0755 $(@D)/build/lib/libcviruntime.so $(1)/usr/lib/libcviruntime.so
endef

define SOPHGO_CVIRUNTIME_INSTALL_STAGING_CMDS
	$(call SOPHGO_CVIRUNTIME_INSTALL_LIBS,$(STAGING_DIR))
	$(foreach h,$(SOPHGO_CVIRUNTIME_HEADERS),\
		$(INSTALL) -D -m 0644 $(@D)/include/$(h) $(STAGING_DIR)/usr/include/cviruntime/$(h)
	)
	$(foreach h,$(SOPHGO_CVIRUNTIME_CXX_HEADERS),\
		$(INSTALL) -D -m 0644 $(@D)/include/runtime/$(h) $(STAGING_DIR)/usr/include/cviruntime/runtime/$(h)
	)
	$(INSTALL) -D -m 0644 $(SOPHGO_CVIRUNTIME_PKGDIR)/cviruntime.pc \
		$(STAGING_DIR)/usr/lib/pkgconfig/cviruntime.pc
endef

define SOPHGO_CVIRUNTIME_INSTALL_TARGET_CMDS
	$(call SOPHGO_CVIRUNTIME_INSTALL_LIBS,$(TARGET_DIR))
	$(if $(BR2_PACKAGE_SOPHGO_CVIRUNTIME_TEST),\
		$(INSTALL) -D -m 0755 $(@D)/build/npu_test $(TARGET_DIR)/usr/bin/npu_test)
endef

$(eval $(generic-package))

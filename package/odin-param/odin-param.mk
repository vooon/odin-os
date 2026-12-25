# SPDX-License-Identifier: GPL-2.0-or-later
################################################################################
#
# odin-param
#
################################################################################

ODIN_PARAM_VERSION = 0.1.0
ODIN_PARAM_SITE = $(call github,vooon,odin-param,v$(ODIN_PARAM_VERSION))
ODIN_PARAM_LICENSE = Apache-2.0
ODIN_PARAM_LICENSE_FILES = LICENSE
ODIN_PARAM_INSTALL_STAGING = YES
# The host packages are for the definition tool, which runs from the source
# tree (see below); the target build itself does not use Python.
ODIN_PARAM_DEPENDENCIES = json-c libubox ubus host-python3 host-python-pyyaml
ODIN_PARAM_CONF_OPTS = -DODIN_PARAM_SERVICE=ON -DBUILD_TESTING=OFF

define ODIN_PARAM_INSTALL_INIT
	$(INSTALL) -D -m 0755 $(ODIN_PARAM_PKGDIR)/param.init $(TARGET_DIR)/etc/init.d/param
	$(INSTALL) -d -m 0755 $(TARGET_DIR)/usr/share/odin/params.d
endef
ODIN_PARAM_POST_INSTALL_TARGET_HOOKS += ODIN_PARAM_INSTALL_INIT

# The definition tool, for packages that have parameters. It is run from
# odin-param's source tree with the host Python.
ODIN_PARAM_TOOL = PYTHONPATH=$(ODIN_PARAM_DIR)/python $(HOST_DIR)/bin/python3 -m odin_param

# odin-param-definitions: install the definitions of a package.
#   $(1): the YAML definition file
#   $(2): the short name; gives /usr/share/odin/params.d/<name>.json and
#         the ucode module odin.params.<name> with the names as constants
# The package must list odin-param in its dependencies.
define odin-param-definitions
	$(ODIN_PARAM_TOOL) check $(1)
	mkdir -p $(TARGET_DIR)/usr/share/odin/params.d $(TARGET_DIR)/usr/share/ucode/odin/params
	$(ODIN_PARAM_TOOL) compile $(1) -o $(TARGET_DIR)/usr/share/odin/params.d/$(2).json
	$(ODIN_PARAM_TOOL) ucode $(1) -o $(TARGET_DIR)/usr/share/ucode/odin/params/$(2).uc
endef

$(eval $(cmake-package))

ARCH:=aarch64
SUBTARGET:=an7581
BOARDNAME:=AN7581 / AN7566 / AN7551
CPU_TYPE:=cortex-a53
KERNELNAME:=Image dtbs
FEATURES+=pwm audio

# NPU firmware pairs are device-specific and declared in image/an7581.mk.
DEFAULT_PACKAGES += kmod-nf-conntrack-bridge uboot-envtools

define Target/Description
	Build firmware images for Airoha an7581 ARM based boards.
endef

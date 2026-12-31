# Links the layer and a prelinked guest (guest/prelink.sh) into build/NAME/NAME.nro.
#
#   make NAME=hello GUEST=build/hello.guest.o
#
#   ROOT      folder on the SD card that is "/" for the guest (sdmc:/NAME)
#   APP       C files of your own with lx_app_init() and lx_app_env[], see src/lx.h
#   GL=1      adds GLFW on Mesa EGL (switch-mesa and switch-libdrm_nouveau)
#   DEFINES, EXTRA_LDFLAGS, TITLE, AUTHOR, VERSION, ICON

.SUFFIXES:
ifeq ($(strip $(DEVKITPRO)),)
$(error Set DEVKITPRO, for example: export DEVKITPRO=/opt/devkitpro)
endif
include $(DEVKITPRO)/libnx/switch_rules

NAME        ?= app
ROOT        ?= sdmc:/$(NAME)
ICON        ?= $(LIBNX)/default_icon.jpg
APP_TITLE   := $(or $(TITLE),$(NAME))
APP_AUTHOR  := $(or $(AUTHOR),lxnx)
APP_VERSION := $(or $(VERSION),1.0.0)
O           := build/$(NAME)

SRC   := $(wildcard src/*.c) $(APP) $(if $(GL),src/gl/lx_glfw.c src/gl/lx_fps.c src/gl/lx_gltrace.s)
OBJ   := $(addprefix $(O)/,$(addsuffix .o,$(basename $(notdir $(SRC)))))
VPATH := $(sort $(dir $(SRC)))

# -mtp=soft: tpidr_el0 belongs to the guest's musl, libnx keeps its own thread pointer elsewhere
ARCH    := -march=armv8-a+crc+crypto -mtune=cortex-a57 -mtp=soft -fPIE
CFLAGS  := -g -O2 -Wall -Wno-unused-function -ffunction-sections $(ARCH) -D__SWITCH__ -DLX_ROOT='"$(ROOT)"' \
           -Isrc -I$(PORTLIBS)/include -I$(LIBNX)/include $(DEFINES)
LDFLAGS := -specs=$(LIBNX)/switch.specs -g $(ARCH) -Wl,--wrap=fatalThrow,--wrap=diagAbortWithResult \
           -Wl,-Map,$(O)/$(NAME).map $(EXTRA_LDFLAGS)
LIBS    := $(if $(GL),-lEGL -lglapi -ldrm_nouveau -lstdc++ -lm) -lnx

.PHONY: all clean
all: $(O)/$(NAME).nro

$(O)/$(NAME).nro: $(O)/$(NAME).elf $(O)/$(NAME).nacp
	elf2nro $< $@ --icon=$(ICON) --nacp=$(O)/$(NAME).nacp
	@echo built $@

$(O)/$(NAME).elf: $(OBJ) $(GUEST)
	$(CC) $(LDFLAGS) $^ -L$(PORTLIBS)/lib -L$(LIBNX)/lib $(LIBS) -o $@

$(OBJ): Makefile src/lx.h src/lx_tarfs.h | $(O)
$(O)/%.o: %.c
	$(CC) $(CFLAGS) -c $< -o $@
$(O)/%.o: %.s
	$(CC) -g $(ARCH) -c $< -o $@
$(O):
	mkdir -p $@

clean:
	rm -rf $(O)

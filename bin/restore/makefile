# Put the whole environment back on a new Ubuntu (24.04), as root:   cd; make build; make run
# Copy the folder vault_admin_key of the USB memory to /root first (it holds this makefile, its scripts, and the key).
# The parts can be run one by one, and again: packages user fetch keys tools check
export RESTORE_USER := developer
D := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))
.PHONY: help build run packages user fetch keys tools check
help:
	@sed -n 's/^# \{0,1\}//p' $(firstword $(MAKEFILE_LIST)) >&2
build: packages user fetch keys tools check
	@echo "Built. Next: make run (only when the old PC no longer runs)" >&2
packages:
	$(D)restore_packages_install.sh $(D)packages.txt
user:
	$(D)restore_user_create.sh $(RESTORE_USER) 1001
fetch:
	$(D)restore_fetch.sh $(RESTORE_USER) $(D)vault.conf $(D)id_admin
keys:
	$(D)restore_keys_open.sh $(RESTORE_USER)
tools:
	$(D)restore_tools_install.sh $(RESTORE_USER)
check:
	$(D)restore_check.sh $(RESTORE_USER)
run:
	$(D)restore_run.sh $(RESTORE_USER)

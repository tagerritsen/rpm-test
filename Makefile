.PHONY: all

NAME := voorbeeld
DESCRIPTION := Een programma dat je groet.
HOMEPAGE := https://example.org/
ARCH := x86_64
BINARY_NAME := voorbeeld

VERSION := 1.0.0
RELEASE_NUMBER := 1

MAINTAINER_NAME := Jan Jansen
MAINTAINER_EMAIL := jan@example.org

COMPANY_NAME := Voorbeeld
REPO_NAME := $(COMPANY_NAME)
REPO_DESCRIPTION := Software Repository van $(COMPANY_NAME)
REPO_URL := https://pkg.example.org

# This must be [a-z-_.]+
COMPANY_NAME_SAFE := voorbeeld
# If there is more than one architecture (besides what this script is
# building for), add them here
ARCH_ALL := $(ARCH)

DATE := $(shell date '+%a %b %d %Y')
DIR := out
DIR_ABS := $(shell realpath $(DIR))
SUDO := sudo
# CentOS is not distributed on Docker Hub anymore, but Red Hat's quay.io does host it
DOCKER_IMAGE := quay.io/centos/centos:stream10 
PACKAGE_NAME := $(NAME)-$(VERSION)

TAR_FILE		:= $(DIR)/rpmbuild/SOURCES/$(PACKAGE_NAME).tar.gz
SPEC_FILE		:= $(DIR)/rpmbuild/SPECS/$(NAME).spec

all: build package repo instructions

clean:
	rm -rfv $(DIR)

dependencies:
	sudo yum install -y rpm-build rpm-sign rpmdevtools createrepo gcc

build: $(DIR)/$(PACKAGE_NAME)/$(BINARY_NAME)

$(DIR)/$(PACKAGE_NAME)/$(BINARY_NAME): src/main.c
	mkdir -p $(DIR)/$(PACKAGE_NAME)
	gcc -Wall -Werror -Wpedantic src/main.c -o "$(DIR)/$(PACKAGE_NAME)/$(BINARY_NAME)"

package: $(TAR_FILE) spec sign-keys
	rpmbuild -ba "$(SPEC_FILE)" \
		--define "_topdir $(DIR_ABS)/rpmbuild"

	GNUPGHOME="$(DIR_ABS)/gpg/home" rpmsign --addsign $(DIR)/rpmbuild/RPMS/$(ARCH)/*.rpm \
		--define "_signature gpg" \
    	--define "_gpg_name $(MAINTAINER_NAME)" \
    	--define "_gpg_path $(DIR_ABS)/gpg/home"


rpmbuild:
	mkdir -p $(DIR)/rpmbuild/{BUILD,RPMS,SRPMS,SOURCES,SPECS}

$(TAR_FILE): rpmbuild $(DIR)/$(PACKAGE_NAME)/$(BINARY_NAME)
	cd "$(DIR)" && tar -czf "$(PACKAGE_NAME).tar.gz" "$(PACKAGE_NAME)"
	mv "$(DIR)/$(PACKAGE_NAME).tar.gz" "$(TAR_FILE)"

spec: rpmbuild
	@echo "Name:           $(NAME)"											 > "$(SPEC_FILE)"
	@echo "Version:        $(VERSION)"										>> "$(SPEC_FILE)"
	@echo "Release:        $(RELEASE_NUMBER)%{?dist}"						>> "$(SPEC_FILE)"
	@echo "Summary:        $(DESCRIPTION)"									>> "$(SPEC_FILE)"
	@echo ""																	>> "$(SPEC_FILE)"
	@echo "License:        Proprietary"										>> "$(SPEC_FILE)"
	@echo "URL:            $(HOMEPAGE)"										>> "$(SPEC_FILE)"
	@echo "Source0:        $(PACKAGE_NAME).tar.gz"							>> "$(SPEC_FILE)"
	@echo "BuildArch:      $(ARCH)"											>> "$(SPEC_FILE)"
	@echo "%global debug_package %{nil}"									>> "$(SPEC_FILE)"
	@echo "%define _enable_debug_package 0"									>> "$(SPEC_FILE)"
	@echo ""																	>> "$(SPEC_FILE)"
	@echo "%description"														>> "$(SPEC_FILE)"
	@echo "$(DESCRIPTION)"													>> "$(SPEC_FILE)"
	@echo ""																	>> "$(SPEC_FILE)"
	@echo "%prep"															>> "$(SPEC_FILE)"
	@echo "%setup -q"														>> "$(SPEC_FILE)"
	@echo ""																	>> "$(SPEC_FILE)"
	@echo "%build"															>> "$(SPEC_FILE)"
	@echo ""																	>> "$(SPEC_FILE)"
	@echo "%install"															>> "$(SPEC_FILE)"
	@echo "mkdir -p %{buildroot}/usr/local/bin"								>> "$(SPEC_FILE)"
	@echo "install -m 0755 $(BINARY_NAME) %{buildroot}/usr/local/bin/$(BINARY_NAME)" >> "$(SPEC_FILE)"
	@echo ""																	>> "$(SPEC_FILE)"
	@echo "%files"															>> "$(SPEC_FILE)"
	@echo "/usr/local/bin/$(BINARY_NAME)"									>> "$(SPEC_FILE)"
	@echo ""																>> $(SPEC_FILE)
	@echo "%changelog"														>> $(SPEC_FILE)
	@echo "* $(DATE) $(MAINTAINER_NAME) <$(MAINTAINER_EMAIL)> - $(VERSION)"	>> $(SPEC_FILE)
	@echo "- New version"												>> $(SPEC_FILE)

repo: makerepo signrepo

makerepo:
	mkdir -p "$(DIR)/rpm-repo"
	cp -v $(DIR)/rpmbuild/RPMS/$(ARCH)/*.rpm "$(DIR)/rpm-repo/"
	createrepo "$(DIR)/rpm-repo"

signrepo: sign-keys
	cp "$(DIR)/gpg/pgp-public.key" "$(DIR)/rpm-repo/pgp-public.key"

sign-keys: $(DIR)/gpg/pgp-public.key

$(DIR)/gpg/home/pubring.kbx:
	mkdir -p $(DIR)/gpg
	echo "Key-Type: RSA"                     > "$(DIR)/gpg/gpg-key.batch"
	echo "Key-Length: 4096"                 >> "$(DIR)/gpg/gpg-key.batch"
	echo "Name-Real: $(MAINTAINER_NAME)"    >> "$(DIR)/gpg/gpg-key.batch"
	echo "Name-Email: $(MAINTAINER_EMAIL)"  >> "$(DIR)/gpg/gpg-key.batch"
	echo "Expire-Date: 0"                   >> "$(DIR)/gpg/gpg-key.batch"
	echo "%no-ask-passphrase"               >> "$(DIR)/gpg/gpg-key.batch"
	echo "%no-protection"                   >> "$(DIR)/gpg/gpg-key.batch"
	echo "%commit"                          >> "$(DIR)/gpg/gpg-key.batch"
	rm -rf "$(DIR)/gpg/home"
	mkdir -p "$(DIR)/gpg/home"
	chmod 700 "$(DIR)/gpg/home"
	GNUPGHOME="$(DIR)/gpg/home" gpg --no-tty --batch --gen-key "$(DIR)/gpg/gpg-key.batch"

$(DIR)/gpg/pgp-public.key: $(DIR)/gpg/home/pubring.kbx
	GNUPGHOME="$(DIR)/gpg/home" gpg --armor --export "$(MAINTAINER_NAME)" > "$(DIR)/gpg/pgp-public.key"


export REPO_URL
export COMPANY_NAME_SAFE
export NAME
export ARCH_ALL

instructions: instructions-preface instructions-core

instructions-preface:
	@echo ""
	@echo "DONE: The .rpm package & repository have been built."
	@echo "Copy $(DIR)/rpm-repo/* to $(REPO_URL) to publish the changes."
	@echo ""
	@echo "On the client machine, run the following commands to add the repo and install the package:"
	@echo ""

instructions-core:
	@echo "cat <<EOF | $(SUDO) tee /etc/yum.repos.d/$(COMPANY_NAME_SAFE).repo"
	@echo "[$(COMPANY_NAME_SAFE)]"
	@echo "name=$(REPO_NAME)"
	@echo "baseurl=$(REPO_URL)"
	@echo "enabled=1"
	@echo "gpgcheck=1"
	@echo "gpgkey=$(REPO_URL)/pgp-public.key"
	@echo "EOF"
	@echo ""
	@echo "$(SUDO) yum install -y $(NAME)"
	@echo "voorbeeld"
	@echo ""

test-docker:
	echo "#!/bin/sh" > "$(DIR)/docker-script.sh"
	$(MAKE) SUDO= instructions-core -s | tee -a "$(DIR)/docker-script.sh"
	chmod +x "$(DIR)/docker-script.sh"
	docker run --rm -it -v "$(shell realpath $(DIR))/docker-script.sh:/script.sh" --entrypoint bash $(DOCKER_IMAGE) /script.sh

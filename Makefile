# Development commands in containers
.PHONY: build install compile test format web sh setup up audit \
	submodule wasm-link wasm-unlink vendor docs clean clean-npm

# Colors when run in terminal
TTY := $(shell [ -t 0 ] && echo -t)
RUN = podman run --rm -i $(TTY) -e TERM --userns=keep-id -e HOME=/tmp
# No network
RUN_OFFLINE = $(RUN) --network=none
NODE_IMAGE = docker.io/library/node:latest
# Node image with project mount
NODE = -v .:/app:z -w /app $(NODE_IMAGE)

# Installed deps, rebuilt when lockfile changes
DEPS = node_modules/.package-lock.json
AUDIT = npm audit --audit-level=moderate
WASM_LINK = node_modules/glslang-wasm
# Remove wasm-link symlink, keep npm package
UNLINK_WASM = test ! -L $(WASM_LINK) || rm $(WASM_LINK)

# VS Code CLI
VSCODE ?= codium
# Shader for make web
FILE ?= examples/lit.frag

build:
	sh scripts/build.sh

install: build
	$(VSCODE) --install-extension build/glsl-vscode-*.vsix --force

compile: $(DEPS)
	$(RUN_OFFLINE) $(NODE) npm run compile

test: $(DEPS)
	$(RUN_OFFLINE) $(NODE) npm test

# Format TS, JS, JSON and CSS
format: $(DEPS)
	$(RUN_OFFLINE) $(NODE) node_modules/.bin/prettier --write .

# Serve preview of FILE at localhost:8080 without VS Code
web: $(DEPS)
	$(RUN) -p 127.0.0.1:8080:8080 $(NODE) sh -c 'npm run compile && node out/tools/web.js $(FILE)'

# Shell with Debian prompt colors
sh:
	$(RUN) $(NODE) bash --rcfile /etc/skel/.bashrc

# Update image, install deps and audit
setup:
	podman pull $(NODE_IMAGE)
	$(UNLINK_WASM)
	$(RUN) $(NODE) sh -c 'npm ci && $(AUDIT)'

$(DEPS): package-lock.json
	$(MAKE) setup

# Update deps to latest minor and patch versions
up:
	$(UNLINK_WASM)
	$(RUN) $(NODE) sh -c 'npm update --save && $(AUDIT)'

# Fix vulnerable deps
audit: $(DEPS)
	$(UNLINK_WASM)
	$(RUN) $(NODE) sh -c 'npm audit fix && $(AUDIT)'

# Clone or reset to pinned commit
submodule:
	git submodule update --init vendor/glslang-wasm

# Use submodule instead of npm package, build if needed
wasm-link: $(DEPS)
	test -f vendor/glslang-wasm/dist/index.js || $(MAKE) -C vendor/glslang-wasm build
	rm -rf $(WASM_LINK)
	ln -s ../vendor/glslang-wasm $(WASM_LINK)

# Switch back to npm package
wasm-unlink: setup

# Check out doc submodules
vendor:
	sh scripts/vendor.sh

# Regenerate data/*.json from doc submodules
docs: vendor $(DEPS)
	$(RUN_OFFLINE) $(NODE) npm run gen:docs

clean:
	rm -rf out build/*.vsix build/reuse.spdx

clean-npm: clean
	rm -rf node_modules

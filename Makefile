PREFIX ?= /usr/local/bin
APPDIR ?= /Applications

.PHONY: build test app install install-app clean

# CLI binaries: bin/vouch, bin/vouchd
build:
	go build -o bin/vouch ./cmd/vouch
	go build -o bin/vouchd ./cmd/vouchd

test:
	go vet ./...
	go test -race ./...

# macOS app with vouchd and vouch bundled: build/Vouch.app
app:
	./scripts/build-app.sh

# Install the vouch CLI (used by agents) and vouchd.
install: build
	cp bin/vouch $(PREFIX)/vouch
	cp bin/vouchd $(PREFIX)/vouchd

# Install Vouch.app into /Applications.
install-app: app
	rm -rf "$(APPDIR)/Vouch.app"
	cp -R build/Vouch.app "$(APPDIR)/Vouch.app"

clean:
	rm -rf bin/ build/ app/.build

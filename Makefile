# Xcode statt der Command Line Tools verwenden, auch wenn xcode-select anders steht.
export DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer

BUILD_DIR := build
APP := $(BUILD_DIR)/Build/Products/Debug/Mesh Build Stats.app
CORE := Packages/MeshBuildStatsCore

.PHONY: project build test run demo screenshots probe install release clean

project:
	xcodegen generate --quiet

# Debug-Builds signieren mit einem „Apple Development“-Zertifikat aus dem Schlüsselbund, falls
# eines da ist, sonst ad hoc. Die Widgets brauchen die Team-Signatur (App Group mit Team-ID).
DEV_IDENTITY ?= $(shell security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)
DEV_TEAM ?= $(shell [ -n "$(DEV_IDENTITY)" ] && security find-certificate -c "$(DEV_IDENTITY)" -p 2>/dev/null | openssl x509 -noout -subject 2>/dev/null | sed -n 's/.*OU *= *\([A-Z0-9]*\).*/\1/p')
DEBUG_SIGNING := $(if $(DEV_TEAM),CODE_SIGN_IDENTITY="$(DEV_IDENTITY)" DEVELOPMENT_TEAM=$(DEV_TEAM),)

build: project
	xcodebuild -project MeshBuildStats.xcodeproj -scheme MeshBuildStats -configuration Debug \
		-derivedDataPath $(BUILD_DIR) -quiet build $(DEBUG_SIGNING)

# Tests des Kerns, danach muss die App bauen.
test:
	cd $(CORE) && swift test
	$(MAKE) build

run: build
	-pkill -x "Mesh Build Stats"
	@while pgrep -qx "Mesh Build Stats"; do sleep 0.2; done
	open "$(APP)"

# Mit Demo-Werten statt meshbuild (nur Debug), z. B. für Screenshots.
demo: build
	-pkill -x "Mesh Build Stats"
	@while pgrep -qx "Mesh Build Stats"; do sleep 0.2; done
	MESHBUILDSTATS_DEMO=1 "$(APP)/Contents/MacOS/Mesh Build Stats" &

# Rendert die README-Bilder nach screenshots/ (nur Debug, nur Demo-Werte, Hell und Dunkel).
screenshots: build
	MESHBUILDSTATS_SCREENSHOTS="$(CURDIR)/screenshots" "$(APP)/Contents/MacOS/Mesh Build Stats"

# Eine echte Abfrage über meshbuild, Ergebnis als Text (nur Debug).
probe: build
	MESHBUILDSTATS_PROBE=1 "$(APP)/Contents/MacOS/Mesh Build Stats"

# Release-Build (ohne Demo- und Prüfmodi) nach ~/Applications und starten. Signiert wie der
# Debug-Build mit „Apple Development“, damit die Widgets Daten bekommen. Kein Notarisieren,
# nur für diesen Mac.
INSTALL_DIR ?= $(HOME)/Applications
install: project
	xcodebuild -project MeshBuildStats.xcodeproj -scheme MeshBuildStats -configuration Release \
		-derivedDataPath $(BUILD_DIR) -quiet build $(DEBUG_SIGNING)
	-pkill -x "Mesh Build Stats"
	@while pgrep -qx "Mesh Build Stats"; do sleep 0.2; done
	mkdir -p "$(INSTALL_DIR)"
	rm -rf "$(INSTALL_DIR)/Mesh Build Stats.app"
	cp -R "$(BUILD_DIR)/Build/Products/Release/Mesh Build Stats.app" "$(INSTALL_DIR)/"
	open "$(INSTALL_DIR)/Mesh Build Stats.app"

# Notarisiertes DMG mit Developer ID (docs/release.md). Auf GitHub baut es release.yml
# zu jedem Tag vX.Y.Z.
release:
	scripts/release.sh

clean:
	rm -rf $(BUILD_DIR) MeshBuildStats.xcodeproj

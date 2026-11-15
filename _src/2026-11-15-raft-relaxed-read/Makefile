# Run: make -C _src/2026-11-15-raft-relaxed-read
# Requires rsvg-convert (macOS: brew install librsvg).
# The SVG defines the output dimensions: 1600 x 800 (2:1).

RSVG_CONVERT ?= rsvg-convert
BANNER := raft-relaxed-read-banner.png

.PHONY: all clean
.DELETE_ON_ERROR:

all: $(BANNER)

$(BANNER): raft-relaxed-read-banner.svg raft-relaxed-read-banner-bg.png Makefile
	$(RSVG_CONVERT) --output "$@" "$<"

clean:
	rm -f $(BANNER)

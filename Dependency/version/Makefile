ALL: version.h

version.h: FORCE
	bash ../../Tools/generate_version_header.sh

.PHONY: FORCE install clean distclean

install: ALL

clean:
	-rm version.h 2>/dev/null

distclean: clean

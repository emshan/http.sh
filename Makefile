PREFIX ?= ~/.local

install:
	mkdir -p $(PREFIX)/bin
	cp http.sh $(PREFIX)/bin/http.sh
	chmod +x $(PREFIX)/bin/http.sh

uninstall:
	rm -f $(PREFIX)/bin/http.sh

.PHONY: install uninstall

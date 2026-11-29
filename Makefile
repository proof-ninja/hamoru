.PHONY: all build dist serve clean

all: dist

build:
	dune build ./src/main.bc.wasm.js

dist: build
	rm -rf dist && mkdir dist
	cp web/* dist/
	cp -r _build/default/src/main.bc.wasm.js _build/default/src/main.bc.wasm.assets dist/
	chmod -R u+w dist

serve: dist
	cd dist && python3 -m http.server 8000

clean:
	dune clean && rm -rf dist

.PHONY: all build dist clean

all: dist

build:
	dune build --profile release ./src/main.bc.js

dist: build
	rm -rf dist && mkdir dist
	cp web/* dist/
	cp _build/default/src/main.bc.js dist/
	chmod -R u+w dist

clean:
	dune clean && rm -rf dist

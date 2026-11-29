(lang dune 3.17)

(name pure-intonation)

(generate_opam_files true)

(source
 (github proof-ninja/pure-intonation))

(package
 (name pure-intonation)
 (synopsis "Harmony director with just intonation for the web")
 (allow_empty)
 (depends
  (ocaml (>= 4.14))
  (js_of_ocaml (>= 6.0))
  (js_of_ocaml-ppx (>= 6.0))
  (wasm_of_ocaml-compiler (>= 6.0))))

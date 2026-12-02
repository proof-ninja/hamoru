(lang dune 3.17)

(name pure-intonation)

(generate_opam_files true)

(license MIT)

(authors "proof-ninja")

(maintainers "proof-ninja")

(source
 (github proof-ninja/hamoru))

(package
 (name pure-intonation)
 (synopsis "Harmony director with just intonation for the web")
 (allow_empty)
 (depends
  (ocaml (>= 4.14))
  (js_of_ocaml (>= 6.0))
  (js_of_ocaml-ppx (>= 6.0))))

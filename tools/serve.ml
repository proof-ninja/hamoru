#load "unix.cma";;

let root = if Array.length Sys.argv > 1 then Sys.argv.(1) else "."
let port = if Array.length Sys.argv > 2 then int_of_string Sys.argv.(2) else 8000

let mime path =
  match Filename.extension path with
  | ".html" -> "text/html; charset=utf-8"
  | ".css" -> "text/css; charset=utf-8"
  | ".js" -> "text/javascript; charset=utf-8"
  | ".wasm" -> "application/wasm"
  | ".json" | ".map" -> "application/json"
  | ".svg" -> "image/svg+xml"
  | ".png" -> "image/png"
  | _ -> "application/octet-stream"

let read_file path = In_channel.with_open_bin path In_channel.input_all

let respond oc status ctype body =
  Printf.fprintf oc
    "HTTP/1.1 %s\r\nContent-Type: %s\r\nContent-Length: %d\r\nCache-Control: no-cache\r\nConnection: close\r\n\r\n%s"
    status ctype (String.length body) body;
  flush oc

let request_path line =
  match String.split_on_char ' ' line with
  | "GET" :: target :: _ ->
      let p = List.hd (String.split_on_char '?' target) in
      if List.mem ".." (String.split_on_char '/' p) then None
      else Some (if String.ends_with ~suffix:"/" p then p ^ "index.html" else p)
  | _ -> None

let handle fd =
  let ic = Unix.in_channel_of_descr fd and oc = Unix.out_channel_of_descr fd in
  (try
     let line = String.trim (input_line ic) in
     (match request_path line with
      | None -> respond oc "400 Bad Request" "text/plain" "bad request"
      | Some p ->
          let file = Filename.concat root (String.sub p 1 (String.length p - 1)) in
          if Sys.file_exists file && not (Sys.is_directory file) then begin
            respond oc "200 OK" (mime file) (read_file file);
            Printf.printf "200 %s\n%!" p
          end
          else begin
            respond oc "404 Not Found" "text/plain" "not found";
            Printf.printf "404 %s\n%!" p
          end)
   with _ -> ());
  Unix.close fd

let () =
  Sys.set_signal Sys.sigpipe Sys.Signal_ignore;
  let sock = Unix.socket Unix.PF_INET Unix.SOCK_STREAM 0 in
  Unix.setsockopt sock Unix.SO_REUSEADDR true;
  Unix.bind sock (Unix.ADDR_INET (Unix.inet_addr_loopback, port));
  Unix.listen sock 16;
  Printf.printf "http://localhost:%d/ (%s)\n%!" port root;
  while true do
    let fd, _ = Unix.accept sock in
    handle fd
  done

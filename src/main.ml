open Js_of_ocaml
module U = Js.Unsafe

let just_ratios =
  [| (1, 1); (25, 24); (9, 8); (6, 5); (5, 4); (4, 3);
     (25, 18); (3, 2); (25, 16); (5, 3); (9, 5); (15, 8) |]

let doremi = [| "ド"; "ド♯"; "レ"; "ミ♭"; "ミ"; "ファ"; "ファ♯"; "ソ"; "ラ♭"; "ラ"; "シ♭"; "シ" |]
let german = [| "C"; "Cis"; "D"; "Es"; "E"; "F"; "Fis"; "G"; "As"; "A"; "B"; "H" |]

type temperament = Just | Equal

let a4 = ref 440.
let root = ref 0
let temperament = ref Just

let low_note = 48
let high_note = 84

let pc n = ((n mod 12) + 12) mod 12
let is_black n = List.mem (pc n) [ 1; 3; 6; 8; 10 ]

let et_freq midi = !a4 *. (2. ** (float_of_int (midi - 69) /. 12.))

let freq midi =
  match !temperament with
  | Equal -> et_freq midi
  | Just ->
      let i = pc (midi - !root) in
      let n, d = just_ratios.(i) in
      et_freq (midi - i) *. float_of_int n /. float_of_int d

let num x = U.inject (Js.number_of_float x)
let call o m args = U.meth_call o m (Array.of_list args)
let get o k = U.get o (Js.string k)

type audio = { ctx : U.any; out : U.any; vol : U.any; wave : U.any }

let audio : audio option ref = ref None

let volume = ref 0.5
let master_level () = 4. *. !volume *. !volume

let make_audio () =
  let ctor = get U.global "AudioContext" in
  let ctor = if Js.Optdef.test ctor then ctor else get U.global "webkitAudioContext" in
  let ctx = U.new_obj ctor [||] in
  let comp = call ctx "createDynamicsCompressor" [] in
  U.set (get comp "threshold") (Js.string "value") (num (-12.));
  U.set (get comp "ratio") (Js.string "value") (num 6.);
  let master = call ctx "createGain" [] in
  let vol = call ctx "createGain" [] in
  U.set (get vol "gain") (Js.string "value") (num (master_level ()));
  ignore (call master "connect" [ comp ]);
  ignore (call comp "connect" [ vol ]);
  ignore (call vol "connect" [ get ctx "destination" ]);
  let partials = [| 0.; 1.; 0.45; 0.22; 0.12; 0.06; 0.03; 0.015 |] in
  let f32 a =
    U.new_obj (get U.global "Float32Array")
      [| U.inject (Js.array (Array.map Js.number_of_float a)) |]
  in
  let real = f32 (Array.make (Array.length partials) 0.) in
  let wave = call ctx "createPeriodicWave" [ real; f32 partials ] in
  { ctx; out = master; vol; wave }

let get_audio () =
  let a =
    match !audio with
    | Some a -> a
    | None ->
        let a = make_audio () in
        audio := Some a;
        a
  in
  if Js.to_string (get a.ctx "state") <> "running" then ignore (call a.ctx "resume" []);
  a

let now a = Js.float_of_number (get a.ctx "currentTime")

type voice = { osc : U.any; amp : U.any }

let voices : (int, voice) Hashtbl.t = Hashtbl.create 16

let start_voice midi =
  let a = get_audio () in
  let t = now a in
  let osc = call a.ctx "createOscillator" [] in
  ignore (call osc "setPeriodicWave" [ a.wave ]);
  ignore (call (get osc "frequency") "setValueAtTime" [ num (freq midi); num t ]);
  let amp = call a.ctx "createGain" [] in
  let g = get amp "gain" in
  ignore (call g "setValueAtTime" [ num 0.; num t ]);
  ignore (call g "linearRampToValueAtTime" [ num 0.3; num (t +. 0.06) ]);
  ignore (call osc "connect" [ amp ]);
  ignore (call amp "connect" [ a.out ]);
  ignore (call osc "start" [ num t ]);
  Hashtbl.replace voices midi { osc; amp }

let stop_voice midi =
  match (Hashtbl.find_opt voices midi, !audio) with
  | Some v, Some a ->
      let t = now a in
      let g = get v.amp "gain" in
      ignore (call g "cancelScheduledValues" [ num t ]);
      ignore (call g "setValueAtTime" [ get g "value"; num t ]);
      ignore (call g "linearRampToValueAtTime" [ num 0.; num (t +. 0.12) ]);
      ignore (call v.osc "stop" [ num (t +. 0.15) ]);
      Hashtbl.remove voices midi
  | _ -> Hashtbl.remove voices midi

let retune_voices () =
  match !audio with
  | None -> ()
  | Some a ->
      let t = now a in
      Hashtbl.iter
        (fun midi v ->
          ignore
            (call (get v.osc "frequency") "setTargetAtTime"
               [ num (freq midi); num t; num 0.02 ]))
        voices

let doc = Dom_html.document
let by_id id = Dom_html.getElementById id

let key_elems : (int, Dom_html.divElement Js.t) Hashtbl.t =
  Hashtbl.create 40

let refresh_key midi =
  match Hashtbl.find_opt key_elems midi with
  | None -> ()
  | Some el ->
      if Hashtbl.mem voices midi then el##.classList##add (Js.string "on")
      else el##.classList##remove (Js.string "on")

let refresh_all () = Hashtbl.iter (fun m _ -> refresh_key m) key_elems

let toggle midi =
  if Hashtbl.mem voices midi then stop_voice midi else start_voice midi;
  refresh_key midi

let stop_all () =
  Hashtbl.fold (fun m _ acc -> m :: acc) voices [] |> List.iter stop_voice;
  refresh_all ()

let white_count =
  let c = ref 0 in
  for n = low_note to high_note do
    if not (is_black n) then incr c
  done;
  !c

let build_keyboard () =
  let kb = by_id "keyboard" in
  let whites = ref 0 in
  for midi = low_note to high_note do
    let el = Dom_html.createDiv doc in
    let black = is_black midi in
    el##.className := Js.string (if black then "key black" else "key white");
    let hue = pc midi * 30 in
    ignore
      (el##.style##setProperty (Js.string "--c")
         (Js.string (Printf.sprintf "hsl(%d 85%% 82%%)" hue))
         Js.undefined);
    if black then begin
      let left = float_of_int !whites /. float_of_int white_count *. 100. in
      el##.style##.left := Js.string (Printf.sprintf "%.4f%%" left)
    end
    else incr whites;
    if not black then begin
      let label = Dom_html.createSpan doc in
      label##.className := Js.string "label";
      label##.textContent := Js.some (Js.string doremi.(pc midi));
      Dom.appendChild el label
    end;
    el##.onclick :=
      Dom_html.handler (fun _ ->
          toggle midi;
          Js._false);
    Dom.appendChild kb el;
    Hashtbl.replace key_elems midi el
  done;
  let scroller = by_id "kb-scroll" in
  let w k = Js.float_of_number (get scroller k) in
  U.set scroller (Js.string "scrollLeft") (num ((w "scrollWidth" -. w "clientWidth") /. 2.))

let select_value id =
  match Dom_html.getElementById_coerce id Dom_html.CoerceTo.select with
  | Some s -> s
  | None -> failwith id

let on_change sel f =
  sel##.onchange :=
    Dom_html.handler (fun _ ->
        f (Js.to_string sel##.value);
        retune_voices ();
        refresh_all ();
        Js._true)

let setup_controls () =
  let tuning_sel = select_value "tuning" in
  Array.iteri
    (fun i name ->
      let o = Dom_html.createOption doc in
      o##.value := Js.string (string_of_int i);
      o##.textContent :=
        Js.some (Js.string (Printf.sprintf "純正律 %s（%s）" doremi.(i) name));
      Dom.appendChild tuning_sel o)
    german;
  let eq = Dom_html.createOption doc in
  eq##.value := Js.string "equal";
  eq##.textContent := Js.some (Js.string "平均律");
  Dom.appendChild tuning_sel eq;
  tuning_sel##.value := Js.string "0";
  on_change tuning_sel (fun v ->
      if v = "equal" then temperament := Equal
      else begin
        temperament := Just;
        root := int_of_string v
      end);
  on_change (select_value "a4") (fun v -> a4 := float_of_string v);
  (match Dom_html.getElementById_coerce "volume" Dom_html.CoerceTo.input with
  | None -> ()
  | Some vol ->
      vol##.oninput :=
        Dom_html.handler (fun _ ->
            volume := float_of_string (Js.to_string vol##.value) /. 100.;
            (match !audio with
            | None -> ()
            | Some a ->
                ignore
                  (call (get a.vol "gain") "setTargetAtTime"
                     [ num (master_level ()); num (now a); num 0.03 ]));
            Js._true));
  (by_id "stop")##.onclick :=
    Dom_html.handler (fun _ ->
        stop_all ();
        Js._false)

(** HTML 側から <script src="main.bc.js"> で呼ばれるエントリポイント *)
let () =
  setup_controls ();
  build_keyboard ()

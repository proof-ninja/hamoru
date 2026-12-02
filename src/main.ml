open Js_of_ocaml
module U = Js.Unsafe

let pure_ratios =
  [| (1, 1); (25, 24); (9, 8); (6, 5); (5, 4); (4, 3);
     (25, 18); (3, 2); (25, 16); (5, 3); (9, 5); (15, 8) |]

type note = int (* MIDI NO (半音で並べた音のindex) *)

let doremi = [| "ド"; "ド♯"; "レ"; "ミ♭"; "ミ"; "ファ"; "ファ♯"; "ソ"; "ラ♭"; "ラ"; "シ♭"; "シ" |]
let german = [| "C"; "Cis"; "D"; "Es"; "E"; "F"; "Fis"; "G"; "As"; "A"; "B♭"; "H" |]

type temperament = Pure of note (*root*) | Equal

type setting = { a4: float; temperament: temperament }

let low_note = 48
let high_note = 84

let pc n = ((n mod 12) + 12) mod 12 (*OCamlのmodは負の数になりえるので0-11になるよう調整*)
let is_black n = List.mem (pc n) [ 1; 3; 6; 8; 10 ]

(* 平均律(Equal Temperament)における周波数 *)
let et_freq a4 note = a4 *. (2. ** (float_of_int (note - 69) /. 12.))
(* 純正律(Pure Intonation)における周波数 *)
let pi_freq a4 root note =
  let i = pc (note - root) in
  let n, d = pure_ratios.(i) in
  et_freq a4 (note - i) *. float_of_int n /. float_of_int d

let freq setting note =
  match setting.temperament with
  | Equal -> et_freq setting.a4 note
  | Pure root -> pi_freq setting.a4 root note

let num (x : float) = U.inject x
let call o m args = U.meth_call o m (Array.of_list args)
let get o k = U.get o (Js.string k)

type audio = { ctx : U.any; out : U.any; vol : U.any; wave : U.any }

let master_level volume = 4. *. volume *. volume

let read_volume () =
  match Dom_html.getElementById_coerce "volume" Dom_html.CoerceTo.input with
  | Some vol -> float_of_string (Js.to_string vol##.value) /. 100.
  | None -> 0.5

let make_audio init_volume =
  let ctor = get U.global "AudioContext" in
  let ctor = if Js.Optdef.test ctor then ctor else get U.global "webkitAudioContext" in
  let ctx = U.new_obj ctor [||] in
  let comp = call ctx "createDynamicsCompressor" [] in
  U.set (get comp "threshold") (Js.string "value") (num (-12.));
  U.set (get comp "ratio") (Js.string "value") (num 6.);
  let master = call ctx "createGain" [] in
  let vol = call ctx "createGain" [] in
  U.set (get vol "gain") (Js.string "value") (num (master_level init_volume));
  ignore (call master "connect" [ comp ]);
  ignore (call comp "connect" [ vol ]);
  ignore (call vol "connect" [ get ctx "destination" ]);
  let partials = [| 0.; 1.; 0.45; 0.22; 0.12; 0.06; 0.03; 0.015 |] in
  let f32 a =
    U.new_obj (get U.global "Float32Array")
      [| U.inject (Js.array a) |]
  in
  let real = f32 (Array.make (Array.length partials) 0.) in
  let wave = call ctx "createPeriodicWave" [ real; f32 partials ] in
  { ctx; out = master; vol; wave }

let resume a =
  if Js.to_string (get a.ctx "state") <> "running" then ignore (call a.ctx "resume" [])

let now a : float = get a.ctx "currentTime"

type voice = { osc : U.any; amp : U.any }

let voices : (int, voice) Hashtbl.t = Hashtbl.create 16

let start_voice a setting note =
  resume a;
  let t = now a in
  let osc = call a.ctx "createOscillator" [] in
  ignore (call osc "setPeriodicWave" [ a.wave ]);
  ignore (call (get osc "frequency") "setValueAtTime" [ num (freq setting note); num t ]);
  let amp = call a.ctx "createGain" [] in
  let g = get amp "gain" in
  ignore (call g "setValueAtTime" [ num 0.; num t ]);
  ignore (call g "linearRampToValueAtTime" [ num 0.3; num (t +. 0.06) ]);
  ignore (call osc "connect" [ amp ]);
  ignore (call amp "connect" [ a.out ]);
  ignore (call osc "start" [ num t ]);
  Hashtbl.replace voices note { osc; amp }

let stop_voice a note =
  match Hashtbl.find_opt voices note with
  | Some v ->
      let t = now a in
      let g = get v.amp "gain" in
      ignore (call g "cancelScheduledValues" [ num t ]);
      ignore (call g "setValueAtTime" [ get g "value"; num t ]);
      ignore (call g "linearRampToValueAtTime" [ num 0.; num (t +. 0.12) ]);
      ignore (call v.osc "stop" [ num (t +. 0.15) ]);
      Hashtbl.remove voices note
  | None -> ()

let retune_voices a setting =
  let t = now a in
  Hashtbl.iter
    (fun note v ->
      ignore
        (call (get v.osc "frequency") "setTargetAtTime"
           [ num (freq setting note); num t; num 0.02 ]))
    voices

let doc = Dom_html.document
let by_id id = Dom_html.getElementById id

let key_elems : (int, Dom_html.divElement Js.t) Hashtbl.t =
  Hashtbl.create 40

let refresh_key note =
  match Hashtbl.find_opt key_elems note with
  | None -> ()
  | Some el ->
      if Hashtbl.mem voices note then el##.classList##add (Js.string "on")
      else el##.classList##remove (Js.string "on")

let refresh_all () = Hashtbl.iter (fun m _ -> refresh_key m) key_elems

let select_value id =
  match Dom_html.getElementById_coerce id Dom_html.CoerceTo.select with
  | Some s -> s
  | None -> failwith id

let read_setting () =
  let a4 = float_of_string (Js.to_string (select_value "a4")##.value) in
  let temperament =
    match Js.to_string (select_value "tuning")##.value with
    | "equal" -> Equal
    | v -> Pure (int_of_string v)
  in
  { a4; temperament }

let toggle a note =
  if Hashtbl.mem voices note then stop_voice a note
  else start_voice a (read_setting ()) note;
  refresh_key note

let stop_all a =
  Hashtbl.fold (fun m _ acc -> m :: acc) voices [] |> List.iter (stop_voice a);
  refresh_all ()

let whites_between lo hi =
  List.init (max 0 (hi - lo)) (fun i -> lo + i)
  |> List.filter (fun n -> not (is_black n))
  |> List.length

let white_count = whites_between low_note (high_note + 1)

let build_keyboard a =
  let kb = by_id "keyboard" in
  for note = low_note to high_note do
    let el = Dom_html.createDiv doc in
    let black = is_black note in
    el##.className := Js.string (if black then "key black" else "key white");
    let hue = pc note * 30 in
    ignore
      (el##.style##setProperty (Js.string "--c")
         (Js.string (Printf.sprintf "hsl(%d 85%% 82%%)" hue))
         Js.undefined);
    if black then begin
      let whites = whites_between low_note note in
      let left = float_of_int whites /. float_of_int white_count *. 100. in
      el##.style##.left := Js.string (Printf.sprintf "%.4f%%" left)
    end
    else begin
      let label = Dom_html.createSpan doc in
      label##.className := Js.string "label";
      label##.textContent := Js.some (Js.string doremi.(pc note));
      Dom.appendChild el label
    end;
    el##.onclick :=
      Dom_html.handler (fun _ ->
          toggle a note;
          Js._false);
    Dom.appendChild kb el;
    Hashtbl.replace key_elems note el
  done;
  let scroller = by_id "kb-scroll" in
  let w k : float = get scroller k in
  U.set scroller (Js.string "scrollLeft") (num ((w "scrollWidth" -. w "clientWidth") /. 2.))

let on_change a sel =
  sel##.onchange :=
    Dom_html.handler (fun _ ->
        retune_voices a (read_setting ());
        Js._true)

let setup_controls a =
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
  on_change a tuning_sel;
  on_change a (select_value "a4");
  (match Dom_html.getElementById_coerce "volume" Dom_html.CoerceTo.input with
  | None -> ()
  | Some vol ->
      vol##.oninput :=
        Dom_html.handler (fun _ ->
            ignore
              (call (get a.vol "gain") "setTargetAtTime"
                 [ num (master_level (read_volume ())); num (now a); num 0.03 ]);
            Js._true));
  (by_id "stop")##.onclick :=
    Dom_html.handler (fun _ ->
        stop_all a;
        Js._false)

(** HTML 側から <script src="main.bc.js"> で呼ばれるエントリポイント *)
let () =
  let a = make_audio (read_volume ()) in
  setup_controls a;
  build_keyboard a

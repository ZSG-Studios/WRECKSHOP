//! Fixed native private-file worker. Parent owns timeout, cancellation and all streams.
use std::{io::{self,Read,Write},path::PathBuf};
#[cfg(windows)] #[path="../../../../../../game/shared/networking/connection/private_windows.rs"] mod backend;
#[cfg(all(unix,not(target_os="macos")))] #[path="../../../../../../game/shared/networking/connection/private_unix.rs"] mod backend;
#[cfg(target_os="macos")] #[path="macos.rs"] mod backend;
#[cfg(windows)] mod full_data;
mod stdio;
// Fixed categories only; never include error messages, paths or input values.
std::thread_local! { static FAILURE_STAGE: std::cell::Cell<&'static str> = const { std::cell::Cell::new("invocation") }; }
fn mark(stage:&'static str){FAILURE_STAGE.with(|value|value.set(stage));}
const STAGES:&[&str]=&["invocation","entry-write","input-path","input-mode","input-bytes","native-operation",
 "directory-ancestry","directory-descriptor","directory-path-encoding","directory-create","directory-open-validation",
 "directory-open-ancestry","directory-open-encoding","directory-open","directory-metadata","directory-standard-information",
 "directory-expected-descriptor","directory-observed-descriptor","directory-descriptor-comparison","output-bound","output-write","input-length","input-buffer-guard","input-ack-write","input-eof"];
std::thread_local! { static SINGLE_MODE:std::cell::Cell<bool> = const {std::cell::Cell::new(false)};
 static COMPLETE_OUTPUTS:std::cell::Cell<bool> = const {std::cell::Cell::new(false)}; }
// Only the original inherited stream; no print macros or recursive diagnostics.
fn signal(bytes:&[u8])->bool {
 if bytes.len()>512{return false}
 stdio::output(true).and_then(|mut out|out.write_all(bytes).and_then(|_|out.flush())).is_ok()
}
fn no()->io::Error{io::Error::other("native private operation refused")}
fn number(s:&str)->io::Result<u32>{if s.is_empty() || (s.len()>1&&s.starts_with('0')) || !s.bytes().all(|b|b.is_ascii_digit()){return Err(no())}s.parse().map_err(|_|no())}
fn frame(text:&str)->io::Result<(u32,&str,u32,Vec<u8>)>{
 let text=text.strip_prefix("{\"Version\":1,\"Id\":").ok_or_else(no)?;
 let (id,text)=text.split_once(",\"Operation\":\"").ok_or_else(no)?;
 let (op,text)=text.split_once("\",\"Index\":").ok_or_else(no)?;
 let (index,text)=text.split_once(",\"Bytes\":[").ok_or_else(no)?;
 let text=text.strip_suffix("]}").ok_or_else(no)?;
 let mut bytes=Vec::new();if !text.is_empty(){for s in text.split(','){bytes.push(u8::try_from(number(s)?).map_err(|_|no())?);if bytes.len()>4096{return Err(no())}}}
 Ok((number(id)?,op,number(index)?,bytes))
}
fn response(id:u32,status:&str,bytes:&[u8])->io::Result<()> {
 let payload=bytes.iter().map(u8::to_string).collect::<Vec<_>>().join(",");
 let mut out=stdio::output(false)?;writeln!(out,"{{\"Version\":1,\"Id\":{id},\"Status\":\"{status}\",\"Bytes\":[{payload}]}}")?;out.flush()
}
fn run()->io::Result<()> {
 let args:Vec<_>=std::env::args_os().skip(1).collect();
 if args.len()==1 && args[0]=="--full-data" {
  COMPLETE_OUTPUTS.with(|value|value.set(true));
  #[cfg(windows)] { return full_data::run(); }
  #[cfg(not(windows))] { return Err(no()); }
 }
 if args.len()==1 && args[0]=="--single" {
  SINGLE_MODE.with(|mode|mode.set(true));
  COMPLETE_OUTPUTS.with(|value|value.set(std::env::var_os("WRECKSHOP_PRIVATE_INPUT_LENGTH").is_some()));
  mark("entry-write");
  if !signal(b"private-file-entry:single\n"){return Err(no())}
  mark("input-path");let path=PathBuf::from(std::env::var_os("WRECKSHOP_PRIVATE_PATH").ok_or_else(no)?);
  mark("input-mode");let mode=std::env::var("WRECKSHOP_PRIVATE_MODE").map_err(|_|no())?;
  mark("input-bytes");let mut input=stdio::input()?;let mut bytes=Vec::new();
  if let Some(length)=std::env::var_os("WRECKSHOP_PRIVATE_INPUT_LENGTH") {
   mark("input-length");let length=number(length.to_str().ok_or_else(no)?)? as usize;
   if length>4096{return Err(no())}bytes.resize(length,0);input.read_exact(&mut bytes)?;
   mark("input-buffer-guard");input.no_pending_frame_bytes()?;
   // Parent TBox writer disconnect must occur only AFTER all intended input
   // bytes are consumed. Then still require the original true input EOF.
   mark("input-ack-write");let mut out=stdio::output(false)?;
   out.write_all(b"private-input-consumed\n")?;out.flush()?;
   mark("input-eof");let mut extra=[0];if input.read(&mut extra)?!=0{bytes.fill(0);return Err(no())}
  } else {Read::by_ref(&mut input).take(4097).read_to_end(&mut bytes)?;if bytes.len()>4096{return Err(no())}}
  mark("native-operation");
  #[cfg(windows)] let result=backend::operation_observed(&path,&mode,&bytes,&mut mark);
  #[cfg(not(windows))] let result=backend::operation(&path,&mode,&bytes);
  bytes.fill(0);let mut result=result?;
  mark("output-bound");if result.len()>4096{result.fill(0);return Err(no())}
  mark("output-write");let mut out=stdio::output(false)?;let written=out.write_all(&result).and_then(|_|out.flush());result.fill(0);return written;
 }
 if args.len()!=3 || args[0]!="--control-files"{return Err(no())}
 let role=args[1].to_str().ok_or_else(no)?;if !matches!(role,"server"|"launcher"){return Err(no())}
 let root=PathBuf::from(&args[2]);if !root.is_absolute(){return Err(no())}
 backend::directory_ready(&root)?;
 response(0,"ready",&[])?;
 let mut stdin=stdio::input()?;let mut next=1;
 loop {
  let mut line=Vec::new();loop {let mut b=[0];if stdin.read(&mut b)?==0{if line.is_empty(){return Ok(())}return Err(no())}if b[0]==10{break}line.push(b[0]);if line.len()>32768{return Err(no())}}
  if next>64{return Err(no())}
  let text=std::str::from_utf8(&line).map_err(|_|no())?;let(id,op,index,mut bytes)=frame(text)?;
  if id!=next || !(1..=10).contains(&index){return Err(no())}
  let (mode,suffix)=match(role,op){("server","ReadRequest")|("launcher","ReadRequest")=>("read","request"),("server","WriteReply")=>("write","reply"),("launcher","WriteRequest")=>("write","request"),("launcher","ReadReply")=>("read","reply"),_=>return Err(no())};
  if mode=="read"&&!bytes.is_empty(){return Err(no())}
  let result=backend::operation(&root.join(format!("control-{index}.{suffix}")),mode,&bytes);bytes.fill(0);
  match result{Ok(mut output)=>{let sent=response(id,"ok",&output);output.fill(0);sent?},Err(_)=>{response(id,"refused",&[])?;return Err(no())}}
  next+=1;
 }
}
fn main()->std::process::ExitCode {
 // Never publish panic payloads or let Rust's default diagnostic panic again.
 std::panic::set_hook(Box::new(|_|{}));
 let outcome=std::panic::catch_unwind(run);
 let panicked=outcome.is_err();let success=matches!(outcome,Ok(Ok(())));
 let stage=FAILURE_STAGE.with(|value|value.get());
 let index=STAGES.iter().position(|value|*value==stage).unwrap_or(0) as u8;
 let mut reported=true;
 if !success {
  let text=format!("private-file-failure:{stage}\nnative private file worker refused; evidence preserved\n");
  reported=signal(text.as_bytes());
 }
 let completion=COMPLETE_OUTPUTS.with(|value|value.get());
 if completion && stdio::complete_outputs().is_err() {
  // No confirmed drain. Parent must retain pipes rather than disconnect them.
  return std::process::ExitCode::from(216+index)
 }
 if success{return std::process::ExitCode::SUCCESS}
 if !completion {
  return std::process::ExitCode::from(if panicked{101}else{1});
 }
 // Every normal family is returned only after both actual flush completions.
 std::process::ExitCode::from(40+index+if panicked{128}else if reported{0}else{64})
}

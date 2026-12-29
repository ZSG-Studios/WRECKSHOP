//! Fixed native private-file worker. Parent owns timeout, cancellation and all streams.
use std::{io::{self,Read,Write},path::PathBuf};
#[cfg(windows)] #[path="../../../../../../game/shared/networking/connection/private_windows.rs"] mod backend;
#[cfg(all(unix,not(target_os="macos")))] #[path="../../../../../../game/shared/networking/connection/private_unix.rs"] mod backend;
#[cfg(target_os="macos")] #[path="macos.rs"] mod backend;
#[cfg(windows)] mod full_data;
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
 let mut out=io::stdout().lock();writeln!(out,"{{\"Version\":1,\"Id\":{id},\"Status\":\"{status}\",\"Bytes\":[{payload}]}}")?;out.flush()
}
fn run()->io::Result<()> {
 let args:Vec<_>=std::env::args_os().skip(1).collect();
 if args.len()==1 && args[0]=="--full-data" {
  #[cfg(windows)] { return full_data::run(); }
  #[cfg(not(windows))] { return Err(no()); }
 }
 if args.len()==1 && args[0]=="--single" {
  let path=PathBuf::from(std::env::var_os("WRECKSHOP_PRIVATE_PATH").ok_or_else(no)?);
  let mode=std::env::var("WRECKSHOP_PRIVATE_MODE").map_err(|_|no())?;
  let mut bytes=Vec::new();io::stdin().take(4097).read_to_end(&mut bytes)?;if bytes.len()>4096{return Err(no())}
  let result=backend::operation(&path,&mode,&bytes);bytes.fill(0);let mut result=result?;
  if result.len()>4096{result.fill(0);return Err(no())}
  let mut out=io::stdout().lock();let written=out.write_all(&result).and_then(|_|out.flush());result.fill(0);return written;
 }
 if args.len()!=3 || args[0]!="--control-files"{return Err(no())}
 let role=args[1].to_str().ok_or_else(no)?;if !matches!(role,"server"|"launcher"){return Err(no())}
 let root=PathBuf::from(&args[2]);if !root.is_absolute(){return Err(no())}
 backend::directory_ready(&root)?;
 response(0,"ready",&[])?;
 let mut stdin=io::stdin().lock();let mut next=1;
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
fn main()->std::process::ExitCode{match run(){Ok(())=>std::process::ExitCode::SUCCESS,Err(_)=>{eprintln!("native private file worker refused; evidence preserved");std::process::ExitCode::FAILURE}}}

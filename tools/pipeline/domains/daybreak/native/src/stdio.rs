//! Inherited Windows pipe IO may be overlapped (TBox ignores pair modes).
//! Only original std handles are borrowed. Regular files/console keep std IO.
use std::io::{self,Read,Write};
#[cfg(windows)] mod windows {
 use super::*;
 use std::{ffi::c_void,ptr};
 type Handle=*mut c_void;
 #[repr(C)] struct Overlapped { internal:usize,internal_high:usize,offset:u64,event:Handle }
 #[link(name="kernel32")] unsafe extern "system" {
  fn GetStdHandle(which:u32)->Handle;
  fn GetFileType(handle:Handle)->u32;
  fn CreateEventW(attributes:*const c_void,manual:i32,initial:i32,name:*const u16)->Handle;
  fn CloseHandle(handle:Handle)->i32;
  fn ReadFile(handle:Handle,buffer:*mut c_void,size:u32,read:*mut u32,overlapped:*mut Overlapped)->i32;
  fn WriteFile(handle:Handle,buffer:*const c_void,size:u32,written:*mut u32,overlapped:*mut Overlapped)->i32;
  fn GetOverlappedResult(handle:Handle,overlapped:*mut Overlapped,count:*mut u32,wait:i32)->i32;
  fn FlushFileBuffers(handle:Handle)->i32;
  fn PeekNamedPipe(handle:Handle,buffer:*mut c_void,size:u32,read:*mut u32,available:*mut u32,left:*mut u32)->i32;
 }
 struct Event(Handle);
 impl Drop for Event {fn drop(&mut self){unsafe{CloseHandle(self.0);}}}
 pub(crate) struct Pipe(Handle);
 impl Pipe {
  fn transfer(&self,buffer:*mut c_void,length:usize,write:bool)->io::Result<usize> {
   if length==0{return Ok(0)}
   let length=u32::try_from(length).map_err(|_|io::Error::other("stream bound"))?;
   let event=Event(unsafe{CreateEventW(ptr::null(),1,0,ptr::null())});
   if event.0.is_null(){return Err(io::Error::last_os_error())}
   let mut state=Overlapped{internal:0,internal_high:0,offset:0,event:event.0};let mut count=0;
   let ok=unsafe{if write{WriteFile(self.0,buffer,length,&mut count,&mut state)}else{ReadFile(self.0,buffer,length,&mut count,&mut state)}};
   if ok==0 {
    let error=io::Error::last_os_error();
    if error.raw_os_error()!=Some(997) {
     if !write && matches!(error.raw_os_error(),Some(109|233)){return Ok(0)}
     return Err(error)
    }
   }
   // Obtain the final count from this OVERLAPPED even on immediate success;
   // do not infer async completion/count from ReadFile/WriteFile's output slot.
   // Buffer/state/event stay live; the original parent owns time/cancellation.
   if unsafe{GetOverlappedResult(self.0,&mut state,&mut count,1)}==0 {
    let error=io::Error::last_os_error();
    if !write && matches!(error.raw_os_error(),Some(109|233)){return Ok(0)}
    return Err(error)
   }

   if count>length{return Err(io::Error::other("stream extent"))}Ok(count as usize)
  }
  pub(super) fn complete(&self)->io::Result<()> {
   if unsafe{FlushFileBuffers(self.0)}==0{return Err(io::Error::last_os_error())}Ok(())
  }
  pub(super) fn pending(&self)->io::Result<usize> {
   let mut available=0;
   if unsafe{PeekNamedPipe(self.0,ptr::null_mut(),0,ptr::null_mut(),&mut available,ptr::null_mut())}==0{return Err(io::Error::last_os_error())}
   Ok(available as usize)
  }
 }
 impl Read for Pipe {fn read(&mut self,b:&mut[u8])->io::Result<usize>{self.transfer(b.as_mut_ptr().cast(),b.len(),false)}}
 impl Write for Pipe {
  fn write(&mut self,b:&[u8])->io::Result<usize>{self.transfer(b.as_ptr().cast_mut().cast(),b.len(),true)}
  fn flush(&mut self)->io::Result<()>{Ok(())}
 }
 pub(super) fn pipe(which:i32)->io::Result<Option<Pipe>> {
  let handle=unsafe{GetStdHandle(which as u32)};
  if handle.is_null()||handle as isize == -1{return Err(io::Error::other("standard stream unavailable"))}
  let kind=unsafe{GetFileType(handle)};
  if kind==0{return Err(io::Error::last_os_error())}
  Ok(if kind==3{Some(Pipe(handle))}else{None})
 }
}
pub(super) enum Input {
 Standard(io::Stdin),
 #[cfg(windows)] Pipe(windows::Pipe),
}
impl Read for Input {fn read(&mut self,b:&mut[u8])->io::Result<usize>{match self{Self::Standard(v)=>v.read(b),#[cfg(windows)]Self::Pipe(v)=>v.read(b)}}}
impl Input {
 pub(super) fn no_pending_frame_bytes(&self)->io::Result<()> {
  #[cfg(windows)] if let Self::Pipe(pipe)=self {if pipe.pending()?!=0{return Err(io::Error::other("extra request bytes"))}}
  Ok(())
 }
}
pub(super) enum Output {
 StandardOut(io::Stdout),StandardErr(io::Stderr),
 #[cfg(windows)] Pipe(windows::Pipe),
}
impl Write for Output {
 fn write(&mut self,b:&[u8])->io::Result<usize>{match self{Self::StandardOut(v)=>v.write(b),Self::StandardErr(v)=>v.write(b),#[cfg(windows)]Self::Pipe(v)=>v.write(b)}}
 fn flush(&mut self)->io::Result<()>{match self{Self::StandardOut(v)=>v.flush(),Self::StandardErr(v)=>v.flush(),#[cfg(windows)]Self::Pipe(v)=>v.flush()}}
}
pub(super) fn input()->io::Result<Input> {
 #[cfg(windows)] if let Some(pipe)=windows::pipe(-10)?{return Ok(Input::Pipe(pipe))}
 Ok(Input::Standard(io::stdin()))
}
pub(super) fn output(error:bool)->io::Result<Output> {
 #[cfg(windows)] if let Some(pipe)=windows::pipe(if error{-12}else{-11})?{return Ok(Output::Pipe(pipe))}
 Ok(if error{Output::StandardErr(io::stderr())}else{Output::StandardOut(io::stdout())})
}
// Only selected TBox callers use this terminal completion contract. For pipe
// writers Windows waits until the peer's reads complete before returning.
pub(super) fn complete_outputs()->io::Result<()> {
 for error in [false,true] {
  let mut stream=output(error)?;
  #[cfg(windows)] if let Output::Pipe(pipe)=&mut stream {pipe.complete()?;continue}
  stream.flush()?;
 }
 Ok(())
}

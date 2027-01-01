//! Native Windows current-user-only file adapter. All untrusted values remain data.
use std::{ffi::c_void, fs::{self,File}, io::{self,Read,Write}, os::windows::{ffi::OsStrExt,fs::MetadataExt,io::{AsRawHandle,FromRawHandle}}, path::{Component,Path}, ptr};
type Handle=*mut c_void;
#[repr(C)] struct StandardInfo { allocation:i64, end:i64, links:u32, delete_pending:u8, directory:u8 }
#[repr(C)] struct Attributes { size:u32, descriptor:*mut c_void, inherit:i32 }
#[link(name="kernel32")] unsafe extern "system" {
 fn GetFileInformationByHandleEx(h:Handle,class:u32,p:*mut c_void,size:u32)->i32;
 fn GetCurrentProcess()->Handle; fn CloseHandle(h:Handle)->i32; fn LocalFree(p:Handle)->Handle;
 fn CreateDirectoryW(p:*const u16,a:*const Attributes)->i32;
 fn CreateFileW(p:*const u16,access:u32,share:u32,a:*const Attributes,creation:u32,flags:u32,template:Handle)->Handle;
 fn MoveFileExW(a:*const u16,b:*const u16,flags:u32)->i32;
 fn SetFileInformationByHandle(h:Handle,class:u32,p:*const c_void,size:u32)->i32;
}
#[link(name="advapi32")] unsafe extern "system" {
 fn OpenProcessToken(p:Handle,access:u32,out:*mut Handle)->i32;
 fn GetTokenInformation(t:Handle,class:u32,buf:*mut c_void,len:u32,needed:*mut u32)->i32;
 fn ConvertSidToStringSidW(sid:Handle,out:*mut *mut u16)->i32;
 fn ConvertStringSecurityDescriptorToSecurityDescriptorW(s:*const u16,revision:u32,out:*mut Handle,size:*mut u32)->i32;
 fn ConvertSecurityDescriptorToStringSecurityDescriptorW(s:Handle,revision:u32,info:u32,out:*mut *mut u16,size:*mut u32)->i32;
 fn GetSecurityInfo(h:Handle,kind:u32,info:u32,owner:*mut Handle,group:*mut Handle,dacl:*mut Handle,sacl:*mut Handle,descriptor:*mut Handle)->u32;
}
struct Local(Handle); impl Drop for Local {fn drop(&mut self){if !self.0.is_null(){unsafe{LocalFree(self.0);}}}}
struct Token(Handle); impl Drop for Token {fn drop(&mut self){unsafe{CloseHandle(self.0);}}}
fn no()->io::Error{io::Error::other("private native file operation refused; evidence preserved")}
fn wide(p:&Path)->io::Result<Vec<u16>> {let mut v:Vec<_>=p.as_os_str().encode_wide().collect();if v.contains(&0){return Err(no())}v.push(0);Ok(v)}
unsafe fn text(p:*const u16)->io::Result<String>{if p.is_null(){return Err(no())}let mut n=0;while n<65536 && unsafe{*p.add(n)}!=0{n+=1}if n==65536{return Err(no())}String::from_utf16(unsafe{std::slice::from_raw_parts(p,n)}).map_err(|_|no())}
fn descriptor(dir:bool)->io::Result<Local>{
 let mut h=ptr::null_mut();if unsafe{OpenProcessToken(GetCurrentProcess(),8,&mut h)}==0{return Err(no())}let token=Token(h);
 let mut length=0;unsafe{GetTokenInformation(token.0,1,ptr::null_mut(),0,&mut length);}
 if length==0 || length>65536{return Err(no())}let mut bytes=vec![0u8;length as usize];
 if unsafe{GetTokenInformation(token.0,1,bytes.as_mut_ptr().cast(),length,&mut length)}==0{return Err(no())}
 let sid=unsafe{ptr::read_unaligned(bytes.as_ptr().cast::<Handle>())};let mut sid_string=ptr::null_mut();
 if unsafe{ConvertSidToStringSidW(sid,&mut sid_string)}==0{return Err(no())}let sid_alloc=Local(sid_string.cast());let user=unsafe{text(sid_string)}?;drop(sid_alloc);
 let s=format!("O:{user}D:P(A;{};FA;;;{user})",if dir{"OICI"}else{""});let mut w:Vec<_>=s.encode_utf16().collect();w.push(0);
 let mut out=ptr::null_mut();if unsafe{ConvertStringSecurityDescriptorToSecurityDescriptorW(w.as_ptr(),1,&mut out,ptr::null_mut())}==0{return Err(no())}Ok(Local(out))
}
fn canonical(sd:Handle)->io::Result<String>{let mut out=ptr::null_mut();if unsafe{ConvertSecurityDescriptorToStringSecurityDescriptorW(sd,1,5,&mut out,ptr::null_mut())}==0{return Err(no())}let allocation=Local(out.cast());let value=unsafe{text(out)};drop(allocation);value}
fn ordinary(path:&Path,absent:bool)->io::Result<()> {
 if !path.is_absolute() || path.components().any(|p|matches!(p,Component::ParentDir)){return Err(no())}
 for p in path.ancestors(){if absent&&p==path{continue}let m=fs::symlink_metadata(p)?;if m.file_attributes()&0x400!=0 || m.file_type().is_symlink(){return Err(no())}}
 Ok(())
}
fn open(path:&Path,dir:bool,access:u32,share:u32)->io::Result<File>{
 open_observed(path,dir,access,share,&mut |_| {})
}
fn open_observed(path:&Path,dir:bool,access:u32,share:u32,mark:&mut impl FnMut(&'static str))->io::Result<File>{
 mark("directory-open-ancestry");ordinary(path,false)?;mark("directory-open-encoding");let w=wide(path)?;mark("directory-open");let h=unsafe{CreateFileW(w.as_ptr(),access|0x20000|0x80,share,ptr::null(),3,0x00200000|if dir{0x02000000}else{0},ptr::null_mut())};
 if h as isize == -1{return Err(io::Error::last_os_error())}let f=unsafe{File::from_raw_handle(h)};check_observed(&f,dir,mark)?;Ok(f)
}
fn check(file:&File,dir:bool)->io::Result<()> {
 check_observed(file,dir,&mut |_| {})
}
fn check_observed(file:&File,dir:bool,mark:&mut impl FnMut(&'static str))->io::Result<()> {
 mark("directory-metadata");let m=file.metadata()?;if m.file_attributes()&0x400!=0 || m.is_dir()!=dir || (!dir&&!m.is_file()){return Err(no())}
 mark("directory-standard-information");let mut info=StandardInfo{allocation:0,end:0,links:0,delete_pending:0,directory:0};
 if unsafe{GetFileInformationByHandleEx(file.as_raw_handle(),1,(&mut info as *mut StandardInfo).cast(),std::mem::size_of::<StandardInfo>() as u32)}==0 || (!dir&&info.links!=1){return Err(no())}
 mark("directory-expected-descriptor");let expected=descriptor(dir)?;let mut actual=ptr::null_mut();
 mark("directory-observed-descriptor");
 if unsafe{GetSecurityInfo(file.as_raw_handle(),1,5,ptr::null_mut(),ptr::null_mut(),ptr::null_mut(),ptr::null_mut(),&mut actual)}!=0{return Err(no())}
 let actual=Local(actual);mark("directory-descriptor-comparison");if canonical(expected.0)?!=canonical(actual.0)?{return Err(no())}Ok(())
}
fn parent(path:&Path)->io::Result<File>{open(path.parent().ok_or_else(no)?,true,0,3)}
fn create(path:&Path,bytes:&[u8])->io::Result<()> {
 ordinary(path,true)?;let _parent=parent(path)?;let sd=descriptor(false)?;let a=Attributes{size:std::mem::size_of::<Attributes>() as u32,descriptor:sd.0,inherit:0};let w=wide(path)?;
 let h=unsafe{CreateFileW(w.as_ptr(),0x40000000|0x20000|0x80,0,&a,1,0x00200000,ptr::null_mut())};if h as isize == -1{return Err(io::Error::last_os_error())}
 let mut file=unsafe{File::from_raw_handle(h)};check(&file,false)?;file.write_all(bytes)?;file.sync_all()?;check(&file,false)?;Ok(())
}
pub(super) fn operation(path:&Path,mode:&str,bytes:&[u8])->io::Result<Vec<u8>> {
 operation_observed(path,mode,bytes,&mut |_| {})
}
pub(super) fn operation_observed(path:&Path,mode:&str,bytes:&[u8],mark:&mut impl FnMut(&'static str))->io::Result<Vec<u8>> {
 if bytes.len()>4096{return Err(no())}
 match mode {
 "directory"=>{
 mark("directory-ancestry");ordinary(path,true)?;
 mark("directory-descriptor");let sd=descriptor(true)?;
 let a=Attributes{size:std::mem::size_of::<Attributes>() as u32,descriptor:sd.0,inherit:0};
 mark("directory-path-encoding");let encoded=wide(path)?;
 mark("directory-create");if unsafe{CreateDirectoryW(encoded.as_ptr(),&a)}==0{return Err(io::Error::last_os_error())}
 mark("directory-open-validation");open_observed(path,true,0,3,mark)?;Ok(Vec::new())},
 "read"=>{let _parent=parent(path)?;let mut f=open(path,false,0x80000000,1)?;if f.metadata()?.len()>4096{return Err(no())}let mut b=Vec::new();Read::by_ref(&mut f).take(4097).read_to_end(&mut b)?;check(&f,false)?;if b.len()>4096{b.fill(0);return Err(no())}Ok(b)},
 "write"=>{
 let name=path.file_name().and_then(|p|p.to_str()).ok_or_else(no)?;
 let control=name.strip_prefix("control-").and_then(|s|s.split_once('.')).is_some_and(|(i,s)|i.parse::<u32>().is_ok_and(|n|(1..=10).contains(&n)&&i==n.to_string())&&matches!(s,"request"|"reply"));
 if control {let mut pending=path.as_os_str().to_os_string();pending.push(".pending");let pending=std::path::PathBuf::from(pending);if fs::symlink_metadata(path).is_ok(){return Err(no())}create(&pending,bytes)?;let _parent=parent(path)?;open(&pending,false,0x80000000,1)?;ordinary(path,true)?;if unsafe{MoveFileExW(wide(&pending)?.as_ptr(),wide(path)?.as_ptr(),0)}==0{return Err(io::Error::last_os_error())}open(path,false,0x80000000,1)?;} else {create(path,bytes)?;}
 Ok(Vec::new())},
 "remove-directory"=>{let file=open(path,true,0x10000,0)?;let delete:i32=1;if unsafe{SetFileInformationByHandle(file.as_raw_handle(),4,(&delete as *const i32).cast(),4)}==0{return Err(io::Error::last_os_error())}Ok(Vec::new())},
 "remove"=>{let _parent=parent(path)?;let file=open(path,false,0x10000,0)?;let delete:i32=1;if unsafe{SetFileInformationByHandle(file.as_raw_handle(),4,(&delete as *const i32).cast(),4)}==0{return Err(io::Error::last_os_error())}Ok(Vec::new())},
 _=>Err(no()) }
}
pub(super) fn directory_ready(path: &Path) -> io::Result<()> { open(path,true,0,3).map(|_|()) }

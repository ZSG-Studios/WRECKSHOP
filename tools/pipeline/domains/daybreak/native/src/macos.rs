//! Darwin private-file adapter. Native filesec supplies owner, mode and a non-inheriting empty ACL at creation.
//! API declarations: installed Zig Darwin sys/{acl,fcntl,stat,stdio}.h;
//! filesec ACL pointer convention: apple-oss-distributions/Libc, posix1e/acl_file.c.
use std::{ffi::{c_char,c_void,CString},fs::{self,File,OpenOptions},io::{self,Read,Write},
    os::unix::{ffi::OsStrExt,fs::{MetadataExt,OpenOptionsExt},io::{AsRawFd,FromRawFd}},path::{Path,Component},ptr};
type Opaque=*mut c_void;
unsafe extern "C" {
    fn geteuid()->u32;
    fn acl_init(count:i32)->Opaque;
    fn acl_free(value:Opaque)->i32;
    fn acl_get_fd_np(fd:i32,kind:i32)->Opaque;
    fn acl_get_flagset_np(value:Opaque,flags:*mut Opaque)->i32;
    fn acl_add_flag_np(flags:Opaque,flag:i32)->i32;
    fn acl_set_flagset_np(value:Opaque,flags:Opaque)->i32;
    fn acl_size(value:Opaque)->isize;
    fn acl_copy_ext_native(buffer:Opaque,value:Opaque,size:isize)->isize;
    fn filesec_init()->Opaque;
    fn filesec_free(value:Opaque);
    fn filesec_set_property(value:Opaque,property:i32,input:*const c_void)->i32;
    fn openx_np(path:*const c_char,flags:i32,security:Opaque)->i32;
    fn mkdirx_np(path:*const c_char,security:Opaque)->i32;
    fn renamex_np(from:*const c_char,to:*const c_char,flags:u32)->i32;
}
struct Acl(Opaque);impl Drop for Acl{fn drop(&mut self){if !self.0.is_null(){unsafe{acl_free(self.0);}}}}
struct Security(Opaque,Acl);impl Drop for Security{fn drop(&mut self){if !self.0.is_null(){unsafe{filesec_free(self.0);}}}}
fn no()->io::Error{io::Error::other("native private file operation refused; evidence preserved")}
fn cpath(path:&Path)->io::Result<CString>{CString::new(path.as_os_str().as_bytes()).map_err(|_|no())}
fn ordinary(path:&Path,absent:bool)->io::Result<()> {
    if !path.is_absolute()||path.components().any(|p|matches!(p,Component::ParentDir)){return Err(no())}
    for p in path.ancestors(){if absent&&p==path{continue}if fs::symlink_metadata(p)?.file_type().is_symlink(){return Err(no())}}
    Ok(())
}
fn empty()->io::Result<Acl>{
    let acl=Acl(unsafe{acl_init(0)});if acl.0.is_null(){return Err(io::Error::last_os_error())}
    let mut flags=ptr::null_mut();
    if unsafe{acl_get_flagset_np(acl.0,&mut flags)}!=0||unsafe{acl_add_flag_np(flags,1<<17)}!=0||
       unsafe{acl_set_flagset_np(acl.0,flags)}!=0{return Err(no())}Ok(acl)
}
fn encoded(acl:&Acl)->io::Result<Vec<u8>>{
    let size=unsafe{acl_size(acl.0)};if !(1..=65536).contains(&size){return Err(no())}
    let mut out=vec![0;size as usize];
    if unsafe{acl_copy_ext_native(out.as_mut_ptr().cast(),acl.0,size)}!=size{return Err(no())}Ok(out)
}
fn security(directory:bool)->io::Result<Security>{
    let acl=empty()?;let raw=unsafe{filesec_init()};if raw.is_null(){return Err(no())}let value=Security(raw,acl);
    let mode:u16=if directory{0o700}else{0o600};let uid=unsafe{geteuid()};
    for (property,p) in [(1,(&uid as *const u32).cast::<c_void>()),(4,(&mode as *const u16).cast::<c_void>()),(5,(&value.1.0 as *const Opaque).cast::<c_void>())]{
        if unsafe{filesec_set_property(value.0,property,p)}!=0{return Err(no())}
    }
    Ok(value)
}
fn checked(file:&File,directory:bool)->io::Result<fs::Metadata>{
    let m=file.metadata()?;
    if m.uid()!=unsafe{geteuid()}||m.is_dir()!=directory||(!directory&&(!m.is_file()||m.nlink()!=1))||
        m.mode()&0o7777!=if directory{0o700}else{0o600}{return Err(no())}
    let acl=Acl(unsafe{acl_get_fd_np(file.as_raw_fd(),0x100)});
    if acl.0.is_null()||encoded(&acl)?!=encoded(&empty()?)?{return Err(no())}Ok(m)
}
fn named(path:&Path,file:&File,directory:bool)->io::Result<fs::Metadata>{
    ordinary(path,false)?;
    let m=checked(file,directory)?;let now=fs::symlink_metadata(path)?;
    if now.dev()!=m.dev()||now.ino()!=m.ino()||now.file_type().is_symlink(){return Err(no())}Ok(m)
}
fn opened(path:&Path,directory:bool)->io::Result<File>{
    ordinary(path,false)?;let before=fs::symlink_metadata(path)?;
    let file=OpenOptions::new().read(true).custom_flags(0x100).open(path)?;
    let m=named(path,&file,directory)?;
    if before.dev()!=m.dev()||before.ino()!=m.ino(){return Err(no())}Ok(file)
}
fn parent(path:&Path)->io::Result<File>{opened(path.parent().ok_or_else(no)?,true)}
fn create(path:&Path,bytes:&[u8])->io::Result<()> {
    ordinary(path,true)?;let _parent=parent(path)?;let sec=security(false)?;
    // O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW. No post-creation ACL exposure window.
    let fd=unsafe{openx_np(cpath(path)?.as_ptr(),1|0x200|0x800|0x100|0x1000000,sec.0)};
    if fd<0{return Err(io::Error::last_os_error())}let mut file=unsafe{File::from_raw_fd(fd)};
    checked(&file,false)?;file.write_all(bytes)?;file.sync_all()?;
    if named(path,&file,false)?.len()!=bytes.len() as u64{return Err(no())}Ok(())
}
pub(super) fn directory_ready(path:&Path)->io::Result<()>{opened(path,true).map(|_|())}
pub(super) fn operation(path:&Path,mode:&str,bytes:&[u8])->io::Result<Vec<u8>>{
    if bytes.len()>4096{return Err(no())}
    match mode {
        "directory"=>{
            ordinary(path,true)?;let sec=security(true)?;
            if unsafe{mkdirx_np(cpath(path)?.as_ptr(),sec.0)}!=0{return Err(io::Error::last_os_error())}
            opened(path,true)?;Ok(Vec::new())
        },
        "write"=>{
            let name=path.file_name().and_then(|n|n.to_str()).ok_or_else(no)?;
            let control=name.strip_prefix("control-").and_then(|s|s.split_once('.')).is_some_and(|(i,s)|
                i.parse::<u32>().is_ok_and(|n|(1..=10).contains(&n)&&i==n.to_string())&&matches!(s,"request"|"reply"));
            if control {
                if fs::symlink_metadata(path).is_ok(){return Err(no())}
                let mut name=path.as_os_str().to_os_string();name.push(".pending");let pending=std::path::PathBuf::from(name);
                create(&pending,bytes)?;let original=opened(&pending,false)?;let _parent=parent(path)?;ordinary(path,true)?;
                // RENAME_EXCL: publish the closed original leaf once, never replace an existing result.
                if unsafe{renamex_np(cpath(&pending)?.as_ptr(),cpath(path)?.as_ptr(),4)}!=0{return Err(io::Error::last_os_error())}
                // The published name must still denote the original completed file, not merely another private leaf.
                named(path,&original,false)?;
            }else{create(path,bytes)?}Ok(Vec::new())
        },
        "read"=>{
            let _parent=parent(path)?;let mut file=opened(path,false)?;
            let length=file.metadata()?.len();if length>4096{return Err(no())}let mut out=Vec::new();
            Read::by_ref(&mut file).take(4097).read_to_end(&mut out)?;
            let current=named(path,&file,false)?;
            if out.len()>4096||out.len() as u64!=length||current.len()!=length{out.fill(0);return Err(no())}Ok(out)
        },
        "remove"=>{let _parent=parent(path)?;let file=opened(path,false)?;named(path,&file,false)?;fs::remove_file(path)?;Ok(Vec::new())},
        "remove-directory"=>{let file=opened(path,true)?;named(path,&file,true)?;fs::remove_dir(path)?;Ok(Vec::new())},
        _=>Err(no())
    }
}
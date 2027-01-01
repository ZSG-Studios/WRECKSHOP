//! Fixed ordinary Full application data custody. No selection, verdict interpretation or process inspection.
//! The original caller issues ReadClosed only after its actual Host terminal and data-owner drain.
#![cfg(windows)]
use std::{
    ffi::{c_void,OsStr},
    fs::{self,File,OpenOptions},
    io::{self,Read,Write},
    os::windows::{fs::{MetadataExt,OpenOptionsExt},io::AsRawHandle},
    path::{Component,Path,PathBuf},
};
const REQUEST:&str="full-display-request.json";
const RESULT:&str="full-display-result.json";
const LIMIT:usize=4096;
const REPARSE:u32=0x400;
const OPEN_REPARSE:u32=0x00200000;
const BACKUP:u32=0x02000000;
#[repr(C)]
struct Info {
    attributes:u32,created:[u32;2],accessed:[u32;2],written:[u32;2],volume:u32,
    size_high:u32,size_low:u32,links:u32,index_high:u32,index_low:u32,
}
#[link(name="kernel32")]
unsafe extern "system" {
    fn GetFileInformationByHandle(handle:*mut c_void,info:*mut Info)->i32;
}
#[derive(Clone,Copy,PartialEq,Eq)]
struct Identity {volume:u32,index_high:u32,index_low:u32}
#[derive(Clone,Copy,PartialEq,Eq)]
struct Original {identity:Identity,length:u64}
fn no()->io::Error {io::Error::other("ordinary Full managed data refused; evidence preserved")}
fn inspect(file:&File,directory:bool,single:bool)->io::Result<Original> {
    let metadata=file.metadata()?;
    if metadata.file_attributes()&REPARSE!=0||metadata.is_dir()!=directory||(!directory&&!metadata.is_file()) {return Err(no())}
    let mut information=std::mem::MaybeUninit::<Info>::uninit();
    if unsafe{GetFileInformationByHandle(file.as_raw_handle(),information.as_mut_ptr())}==0 {return Err(io::Error::last_os_error())}
    let information=unsafe{information.assume_init()};
    if information.attributes&REPARSE!=0||(single&&information.links!=1)||
        (!directory&&information.index_high==0&&information.index_low==0) {return Err(no())}
    let length=(u64::from(information.size_high)<<32)|u64::from(information.size_low);
    if !directory&&length!=metadata.len() {return Err(no())}
    Ok(Original{identity:Identity{volume:information.volume,index_high:information.index_high,index_low:information.index_low},length})
}
fn selected_root()->io::Result<PathBuf> {
    let cwd=std::env::current_dir()?;
    if !cwd.is_absolute()||cwd.to_string_lossy().starts_with("\\\\")||
        cwd.components().any(|component|matches!(component,Component::ParentDir|Component::CurDir))||
        cwd.file_name()!=Some(OsStr::new("movement"))||cwd.parent().and_then(Path::file_name)!=Some(OsStr::new("stage")) {return Err(no())}
    let root=cwd.parent().and_then(Path::parent).ok_or_else(no)?.to_path_buf();
    let label=root.file_name().and_then(OsStr::to_str).ok_or_else(no)?;
    let (stamp,leg)=label.rsplit_once("-s1-full").ok_or_else(no)?;
    if stamp.len()<19||leg.is_empty()||!leg.bytes().all(|value|value.is_ascii_digit())||
        !stamp.as_bytes()[..19].iter().enumerate().all(|(index,value)|
            if [4,7,13,16].contains(&index) {*value==b'-'} else if index==10 {*value==b'_'} else {value.is_ascii_digit()}) {return Err(no())}
    let tail=&stamp.as_bytes()[19..];
    if !tail.is_empty()&&(tail.len()<3||tail[0]!=b'_'||!tail[1..].iter().all(u8::is_ascii_digit)) {return Err(no())}
    let mut parent=root.as_path();
    for name in ["multiplayer","movement","experiences","testing",".data"] {
        parent=parent.parent().ok_or_else(no)?;
        if parent.file_name()!=Some(OsStr::new(name)) {return Err(no())}
    }
    Ok(root)
}
struct Leases {directories:Vec<File>,files:Vec<File>}
impl Leases {
    fn new(root:&Path)->io::Result<Self> {
        let mut value=Self{directories:Vec::new(),files:Vec::new()};
        let mut chain:Vec<_>=root.ancestors().collect();chain.reverse();
        for directory in chain {
            let file=OpenOptions::new().read(true).share_mode(3).custom_flags(OPEN_REPARSE|BACKUP).open(directory)?;
            inspect(&file,true,false)?;value.directories.push(file);
        }
        Ok(value)
    }
    fn immutable(&mut self,path:&Path)->io::Result<File> {
        let file=OpenOptions::new().read(true).share_mode(1).custom_flags(OPEN_REPARSE).open(path)?;
        inspect(&file,false,true)?;
        self.files.push(file.try_clone()?);
        Ok(file)
    }
}
fn absent(path:&Path)->io::Result<()> {
    match fs::symlink_metadata(path) {
        Err(error) if error.kind()==io::ErrorKind::NotFound=>Ok(()),
        _=>Err(no()),
    }
}
fn line(input:&mut impl Read)->io::Result<Vec<u8>> {
    let mut value=Vec::with_capacity(16);
    loop {
        let mut byte=[0];input.read_exact(&mut byte)?;
        if byte[0]==b'\n' {return Ok(value)}
        if value.len()==16 {return Err(no())}
        value.push(byte[0]);
    }
}
fn submitted_length(input:&[u8])->io::Result<usize> {
    let digits=input.strip_prefix(b"Submit ").ok_or_else(no)?;
    if digits.is_empty()||digits.len()>4||digits[0]==b'0'||!digits.iter().all(u8::is_ascii_digit) {return Err(no())}
    let length=digits.iter().fold(0usize,|number,digit|number*10+usize::from(*digit-b'0'));
    if !(1..=LIMIT).contains(&length) {return Err(no())}
    Ok(length)
}
fn publish_request(leases:&mut Leases,path:&Path,payload:&[u8])->io::Result<()> {
    absent(path)?;
    // Share-none prevents the game's ordinary immutable reader from consuming
    // a prefix. No ACL, attribute, permission or access-control changes occur.
    let mut writer=OpenOptions::new().read(true).write(true).create_new(true).share_mode(0).custom_flags(OPEN_REPARSE).open(path)?;
    let first=inspect(&writer,false,true)?;
    if first.length!=0 {return Err(no())}
    writer.write_all(payload)?;writer.sync_all()?;
    let completed=inspect(&writer,false,true)?;
    if completed.identity!=first.identity||completed.length!=payload.len() as u64 {return Err(no())}
    drop(writer);
    // The writer must close before this immutable read lease can be acquired.
    // Reopening is not taken as proof of sameness: compare original identity,
    // length and exact submitted bytes before retaining or reporting it.
    let mut original=leases.immutable(path)?;
    if inspect(&original,false,true)?!=completed {return Err(no())}
    let mut observed=vec![0;payload.len()];original.read_exact(&mut observed)?;
    let mut extra=[0];
    if observed!=payload||original.read(&mut extra)?!=0||inspect(&original,false,true)?!=completed {return Err(no())}
    Ok(())
}
fn read_result(leases:&mut Leases,path:&Path)->io::Result<Vec<u8>> {
    let mut original=leases.immutable(path)?;
    let first=inspect(&original,false,true)?;
    let length=usize::try_from(first.length).map_err(|_|no())?;
    if !(1..=LIMIT).contains(&length) {return Err(no())}
    let mut value=vec![0;length];original.read_exact(&mut value)?;
    let mut extra=[0];
    if original.read(&mut extra)?!=0||inspect(&original,false,true)?!=first {return Err(no())}
    Ok(value)
}
pub(super) fn run()->io::Result<()> {
    let root=selected_root()?;
    let mut leases=Leases::new(&root.join("stage").join("movement"))?;
    let request=root.join(REQUEST);let result=root.join(RESULT);
    // One original run only. Existing, redirected, inaccessible or shared
    // entries remain refusals; no deletion, substitute or retry is attempted.
    absent(&request)?;absent(&result)?;
    let mut input=crate::stdio::input()?;
    let mut output=crate::stdio::output(false)?;
    output.write_all(b"ready\n")?;output.flush()?;
    let length=submitted_length(&line(&mut input)?)?;
    let mut payload=vec![0;length];input.read_exact(&mut payload)?;
    let mut terminator=[0];input.read_exact(&mut terminator)?;
    if terminator!=[b'\n'] {return Err(no())}
    publish_request(&mut leases,&request,&payload)?;
    output.write_all(b"submitted\n")?;output.flush()?;
    if line(&mut input)?.as_slice()!=&b"ReadClosed"[..] {return Err(no())}
    // This transports the actual immutable native return, without parsing it,
    // asserting acceptance or deriving any verdict from the authored request.
    let actual=read_result(&mut leases,&result)?;
    writeln!(output,"result {}",actual.len())?;
    output.write_all(&actual)?;output.flush()?;
    // The original parent acknowledges its exact completed read, not merely
    // kernel buffering. Keep immutable original leases until that point.
    if line(&mut input)?.as_slice()!=&b"ResultDrained"[..] {return Err(no())}
    drop(leases);
    Ok(())
}
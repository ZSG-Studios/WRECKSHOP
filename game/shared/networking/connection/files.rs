//! Private development files. The bounded native worker enforces host ownership guards.
use std::{io,path::{Component,Path}};
fn operation(path:&Path,mode:&str,bytes:&[u8])->io::Result<Vec<u8>> {
    if !path.is_absolute() || path.components().any(|c|matches!(c,Component::ParentDir)) {
        return Err(io::Error::other("nonordinary credential path"));
    }
    let mut chain:Vec<_>=path.ancestors().collect();chain.reverse();
    for part in chain {
        if matches!(mode,"directory"|"write") && part==path {continue;}
        let meta=std::fs::symlink_metadata(part)?;
        if meta.file_type().is_symlink(){return Err(io::Error::other("redirected credential path"));}
        #[cfg(windows)] {use std::os::windows::fs::MetadataExt;if meta.file_attributes()&0x400!=0{return Err(io::Error::other("redirected credential path"));}}
    }
    super::private_process::operation(path,mode,bytes)
}
pub(super) fn create_directory(path:&Path)->io::Result<()>{operation(path,"directory",&[]).map(|_|())}
pub(super) fn write_new(path:&Path,bytes:&[u8])->io::Result<()>{operation(path,"write",bytes).map(|_|())}
pub(super) fn read(path:&Path)->io::Result<Vec<u8>>{operation(path,"read",&[])}
pub(super) fn remove(path:&Path)->io::Result<()>{operation(path,"remove",&[]).map(|_|())}

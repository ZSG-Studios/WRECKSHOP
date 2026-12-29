//! Native private worker selection. No script execution; original caller owns operation budgets.
use std::{fs::File,io::{self,Read,Write},path::{Path,Component},process::{Command,Stdio},time::{Duration,Instant}};
use sha2::{Digest,Sha256};
fn no()->io::Error{io::Error::other("native private worker identity or operation refused")}
pub(crate) fn command()->io::Result<(Command,File)> {
 let exe=std::env::current_exe()?;let root=exe.parent().ok_or_else(no)?;
 let path=root.join(if cfg!(windows){"wreckshop-private-files.exe"}else{"wreckshop-private-files"});
 for part in path.ancestors(){let m=std::fs::symlink_metadata(part)?;if m.file_type().is_symlink(){return Err(no())}#[cfg(windows)] {use std::os::windows::fs::MetadataExt;if m.file_attributes()&0x400!=0{return Err(no())}}}
 let expected=std::env::var("WRECKSHOP_PRIVATE_HELPER_SHA256").map_err(|_|no())?;
 if expected.len()!=64 || !expected.bytes().all(|b|b.is_ascii_digit()||(b'A'..=b'F').contains(&b)){return Err(no())}
 let mut opts=std::fs::OpenOptions::new();opts.read(true);#[cfg(windows)] {use std::os::windows::fs::OpenOptionsExt;opts.share_mode(1);}
 let mut file=opts.open(&path)?;if !file.metadata()?.is_file(){return Err(no())}
 let mut hash=Sha256::new();let mut block=[0;65536];loop{let n=file.read(&mut block)?;if n==0{break}hash.update(&block[..n]);}
 let digest=hash.finalize();let mut encoded=String::with_capacity(64);
 const HEX:&[u8;16]=b"0123456789ABCDEF";
 for byte in digest.iter(){encoded.push(HEX[(byte>>4)as usize]as char);encoded.push(HEX[(byte&15)as usize]as char);}
 if encoded!=expected{return Err(no())}
 let mut cmd=Command::new(path);#[cfg(windows)]{use std::os::windows::process::CommandExt;cmd.creation_flags(0x08000000);}
 Ok((cmd,file))
}
pub(crate) fn operation(path:&Path,mode:&str,bytes:&[u8])->io::Result<Vec<u8>>{
 if !path.is_absolute() || path.components().any(|c|matches!(c,Component::ParentDir)) || bytes.len()>4096 || !matches!(mode,"directory"|"write"|"read"|"remove"|"remove-directory"){return Err(no())}
 let (mut command,_image)=command()?;
 let mut child=command.arg("--single").env("WRECKSHOP_PRIVATE_PATH",path).env("WRECKSHOP_PRIVATE_MODE",mode).stdin(Stdio::piped()).stdout(Stdio::piped()).stderr(Stdio::null()).spawn()?;
 let result=(||{if let Some(mut input)=child.stdin.take(){input.write_all(bytes)?;}let end=Instant::now()+Duration::from_secs(10);while child.try_wait()?.is_none(){if Instant::now()>=end{return Err(no())}std::thread::sleep(Duration::from_millis(10));}Ok(())})();
 if result.is_err(){let _=child.kill();let _=child.wait();return Err(no())}
 let output=child.wait_with_output()?;if !output.status.success()||output.stdout.len()>4096{return Err(no())}Ok(output.stdout)
}

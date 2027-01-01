//! Fixed internal Start nomination and bounded child-only bootstrap, not authority.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Role { A, B }
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Nomination { pub run: u64, pub role: Role }
fn number(v: &str) -> Result<u64, &'static str> {
    if v.is_empty() || v.starts_with('0') || !v.bytes().all(|b| b.is_ascii_digit()) {
        return Err("Noncanonical initial Steady number");
    }
    v.parse().map_err(|_| "Initial Steady number overflow")
}
impl Nomination {
    pub fn parse(mode: &str) -> Result<Option<Self>, &'static str> {
        if !mode.starts_with("steady-initial") { return Ok(None); }
        let f: Vec<_> = mode.split(':').collect();
        if f.len()!=7 || f[0]!="steady-initial-v1" || f[5]!="1" {
            return Err("Initial Steady mode differs");
        }
        let role = match (f[1], f[4]) {
            ("OriginalSteadyLeft", "A") => Role::A,
            ("OriginalSteadyRight", "B") => Role::B,
            _ => return Err("Initial Steady variant differs"),
        };
        let run = number(f[2])?;
        let n = Self { run, role };
        if run>268435456 || number(f[3])?!=run || number(f[6])?!=n.capture() {
            return Err("Initial Steady original tuple differs");
        }
        Ok(Some(n))
    }
    pub fn role_name(self)-> &'static str { match self.role {Role::A=>"A",Role::B=>"B"} }
    pub fn variant(self)-> &'static str {
        match self.role {Role::A=>"OriginalSteadyLeft",Role::B=>"OriginalSteadyRight"}
    }
    pub fn capture(self)->u64 { self.run+match self.role {Role::A=>2,Role::B=>3} }
    pub fn mode(self)->String {
        format!("steady-initial-v1:{}:{}:{}:{}:1:{}",self.variant(),self.run,self.run,self.role_name(),self.capture())
    }
}
pub const MAGIC: &str = "WRECKSHOP-STEADY-START-V1|";
pub const LIMIT: usize = 512;
#[derive(Debug, PartialEq, Eq)]
pub struct Delivery {
    pub nomination: Nomination, pub pid: u32, pub created: u64,
    pub supervisor: u32, pub native_capture: String,
}
impl Delivery {
    pub fn encode(&self)->String {
        format!("{MAGIC}{}|{}|{}|{}|{}\n",self.nomination.mode(),self.pid,self.created,self.supervisor,self.native_capture)
    }
    pub fn parse(raw:&str)->Result<Self,&'static str> {
        if raw.len()>LIMIT || !raw.ends_with('\n') || raw[..raw.len()-1].contains(['\r','\n']) {
            return Err("Initial Steady delivery bound differs");
        }
        let f:Vec<_>=raw.strip_suffix('\n').and_then(|v|v.strip_prefix(MAGIC))
            .ok_or("Initial Steady delivery header differs")?.split('|').collect();
        if f.len()!=5 {return Err("Initial Steady delivery fields differ");}
        let nomination=Nomination::parse(f[0])?.ok_or("Initial Steady nomination missing")?;
        let pid=u32::try_from(number(f[1])?).map_err(|_|"Initial Steady PID overflow")?;
        let created=number(f[2])?;
        let supervisor=u32::try_from(number(f[3])?).map_err(|_|"Initial Steady owner overflow")?;
        if f[4].len()!=32 || !f[4].bytes().all(|b|b.is_ascii_hexdigit()) {
            return Err("Initial Steady native capture differs");
        }
        Ok(Self{nomination,pid,created,supervisor,native_capture:f[4].into()})
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    include!("cases/fixed_original_variants_and_default.rs");
    include!("cases/crossed_invalid_and_trailing_fields_refuse.rs");
}
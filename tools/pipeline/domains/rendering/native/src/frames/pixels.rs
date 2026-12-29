//! Sample the original full-size framebuffer. Candidate marks do not establish
//! text content, mesh identity or physical presentation.
use super::*;
use std::io::Cursor;
use png::{ColorType,Decoder,Transformations};

pub(super) fn inspect(path:&Path, width:u32,height:u32,kind:&str)->Result<V>{
    ensure!((320..=7680).contains(&width) && (240..=4320).contains(&height),
        "Image dimensions are outside the witness sampling range");
    let raw=std::fs::read(path)?;
    let mut decoder=Decoder::new(Cursor::new(&raw));
    decoder.set_transformations(Transformations::EXPAND | Transformations::STRIP_16);
    let mut reader=decoder.read_info()?;
    ensure!(reader.info().animation_control.is_none() && reader.info().width==width && reader.info().height==height,
        "Expected one PNG with the readback dimensions");
    let mut data=vec![0; reader.output_buffer_size().context("Invalid PNG output size")?];
    let frame=reader.next_frame(&mut data)?;
    reader.finish()?;
    let stride=match frame.color_type{
        ColorType::Rgba=>4,
        ColorType::Rgb=>3,
        _=>bail!("Expected color PNG evidence"),
    };
    ensure!(frame.width==width && frame.height==height && frame.bit_depth==png::BitDepth::Eight &&
        frame.line_size==width as usize*stride, "Invalid color readback");
    let step=(height/480).max(1) as usize;
    let mut upper_rows=Vec::new();
    let mut lower_rows=Vec::new();
    let mut counts=[0u64;7];
    for y in (0..height).step_by(step){
        let upper=y*100<height*40;
        let lower=y*100>=height*78;
        let prev=counts;
        for x in (0..width).step_by(step){
            let i=y as usize*frame.line_size+x as usize*stride;
            if stride==4 && data[i+3]<240 { continue; }
            let (r,g,b)=(data[i] as i32,data[i+1] as i32,data[i+2] as i32);
            let cyan=b>=150 && g>=120 && g-r>=32 && b>=g;
            let amber=r>=160 && g>=105 && g-b>=34 && r>=g;
            if (upper||lower) && x*100<width*60 {
                if (b>=175 && g>=160 && r>=145) || cyan {counts[if upper{0}else{1}]+=1;}
                if upper && amber {counts[6]+=1;}
            }
            if !lower && (!upper || x*100>=width*60) {
                if b>g && g>r && b<=38 {counts[2]+=1;}
                if b>g && g>r && (45..=150).contains(&b) {counts[3]+=1;}
                if cyan {counts[4]+=1;}
                if amber {counts[5]+=1;}
            }
        }
        if prev[0]!=counts[0] {upper_rows.push(y);}
        if prev[1]!=counts[1] {lower_rows.push(y);}
    }
    let [up,low,clear,blue,cyan,amber,hud]=counts;
    let complete=up>0 && low>0 && blue>0 && (if kind=="blank" {clear>0}else{cyan>0 && amber>0})
        && (kind!="contact" || hud>0);
    Ok(json!({"sha256":strict::digest(&raw),"width":width,"height":height,"step":step,
        "counts":{"upperInk":up,"lowerInk":low,"clearBlue":clear,"worldBlue":blue,
            "worldCyan":cyan,"worldAmber":amber,"upperAmber":hud},
        "upperInkRows":upper_rows,"lowerInkRows":lower_rows,"complete":complete}))
}

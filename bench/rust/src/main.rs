mod orders;

use bson::Document;
use orders::{Order, orders};
use std::time::{Duration, Instant};

const ROUNDS: usize = 40;

fn show(name: &str, times: &mut [Duration], n: usize) {
    times.sort();
    let (best, middle) = (times[0].as_nanos(), times[times.len() / 2].as_nanos());
    println!("{name} best {} middle {}", best / n as u128, middle / n as u128);
}

fn bson_alone() {
    let n = 10_000;
    let list = orders(n as i64);
    let (mut encode, mut decode, mut free, mut free_write) = (vec![], vec![], vec![], vec![]);
    let (mut size, mut total) = (0, 0);
    for _ in 0..ROUNDS {
        let t = Instant::now();
        let data: Vec<Vec<u8>> = list.iter().map(|o| bson::serialize_to_vec(o).unwrap()).collect();
        encode.push(t.elapsed());
        size = data[0].len();

        let t = Instant::now();
        for d in &data {
            let o: Order = bson::deserialize_from_slice(d).unwrap();
            total += o.number as usize + o.lines.len();
        }
        decode.push(t.elapsed());

        let t = Instant::now();
        let docs: Vec<Document> = data.iter().map(|d| Document::from_reader(&d[..]).unwrap()).collect();
        free.push(t.elapsed());

        let t = Instant::now();
        for d in &docs {
            total += d.to_vec().unwrap().len();
        }
        free_write.push(t.elapsed());
    }
    println!("{size} bytes each; nanoseconds for one document ({total})");
    show("bson_encode_type", &mut encode, n);
    show("bson_decode_type", &mut decode, n);
    show("bson_encode_free", &mut free_write, n);
    show("bson_decode_free", &mut free, n);
}

fn main() {
    bson_alone();
}

// The same work as ../../speed.bx, with the official Rust crate.
mod orders;

use bson::{Bson, Document, doc};
use futures::TryStreamExt;
use mongodb::{Client, Collection};
use orders::{Order, order, orders};
use std::time::Instant;

const SINGLE: usize = 500;
const BULK: usize = 10_000;
const FINDS: usize = 1_000;
const WORKERS: usize = 64;
const EACH: usize = 200;
const ALL: usize = 100_000;

fn show(name: &str, since: Instant, n: usize, answer: usize) {
    println!("{name}|Rust|{}|{answer}", since.elapsed().as_nanos() / n as u128);
}

fn bson_alone() {
    let list = orders(BULK as i64);
    for _ in 0..10 {
        let t = Instant::now();
        let data: Vec<Vec<u8>> = list.iter().map(|o| bson::serialize_to_vec(o).unwrap()).collect();
        show("BSON: a type written", t, BULK, data.len());

        let t = Instant::now();
        let mut total = 0;
        for d in &data {
            let o: Order = bson::deserialize_from_slice(d).unwrap();
            total += o.number as usize;
        }
        show("BSON: a type read", t, BULK, total);

        let t = Instant::now();
        let docs: Vec<Document> = data.iter().map(|d| Document::from_reader(&d[..]).unwrap()).collect();
        show("BSON: a free document read", t, BULK, docs.len());

        let t = Instant::now();
        let mut n = 0;
        for d in &docs {
            if !d.to_vec().unwrap().is_empty() {
                n += 1;
            }
        }
        show("BSON: a free document written", t, BULK, n);
    }
}

async fn find(there: &Collection<Order>, ids: &[Bson], i: usize) -> usize {
    let id = ids[i % ids.len()].clone();
    there.find_one(doc! { "_id": id }).await.unwrap().unwrap().lines.len()
}

async fn with_server(uri: &str) -> mongodb::error::Result<()> {
    let client = Client::with_uri_str(uri).await?;
    let db = client.database("bench_rust");
    db.drop().await?;
    let there = db.collection::<Order>("orders");

    for _ in 0..4 {
        let t = Instant::now();
        for i in 0..SINGLE {
            there.insert_one(order(i as i64)).await?;
        }
        show("insert one", t, SINGLE, SINGLE);
    }
    there.drop().await?;

    let list = orders(BULK as i64);
    let mut ids: Vec<Bson> = vec![];
    for _ in 0..4 {
        there.drop().await?;
        let t = Instant::now();
        let made = there.insert_many(&list).await?.inserted_ids;
        show("insert 10,000 at once", t, BULK, made.len());
        ids = (0..BULK).map(|i| made[&i].clone()).collect();
    }

    for _ in 0..4 {
        let t = Instant::now();
        let mut total = 0;
        for i in 0..FINDS {
            total += find(&there, &ids, i * 7).await;
        }
        show("find by id, 1 process", t, FINDS, total);
    }

    let ids = std::sync::Arc::new(ids);
    for _ in 0..4 {
        let t = Instant::now();
        let mut work = vec![];
        for w in 0..WORKERS {
            let (there, ids) = (there.clone(), ids.clone());
            work.push(tokio::spawn(async move {
                let mut n = 0;
                for i in 0..EACH {
                    n += find(&there, &ids, w * 101 + i * 37).await;
                }
                n
            }));
        }
        let mut total = 0;
        for one in work {
            total += one.await.unwrap();
        }
        show("find by id, 64 processes", t, WORKERS * EACH, total);
    }

    for _ in 1..ALL / BULK {
        there.insert_many(&list).await?;
    }
    for _ in 0..3 {
        let t = Instant::now();
        let all: Vec<Order> = there.find(doc! {}).await?.try_collect().await?;
        show("read 100,000 into a type", t, ALL, all.len());
    }
    db.drop().await
}

#[tokio::main]
async fn main() -> mongodb::error::Result<()> {
    match std::env::var("MONGO_URI") {
        Ok(uri) => with_server(&uri).await?,
        Err(_) => bson_alone(),
    }
    Ok(())
}

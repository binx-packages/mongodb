use bson::{DateTime, oid::ObjectId};
use serde::{Deserialize, Serialize};

#[derive(Serialize, Deserialize, Clone)]
pub struct Address {
    pub street: String,
    pub city: String,
    pub postal_code: String,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct Line {
    pub item: String,
    pub cents: i64,
    pub quantity: i64,
}

#[derive(Serialize, Deserialize, Clone)]
pub struct Order {
    #[serde(rename = "_id", skip_serializing_if = "Option::is_none")]
    pub id: Option<ObjectId>,
    pub number: i64,
    pub customer: String,
    pub paid: bool,
    pub weight: f64,
    pub placed: DateTime,
    pub tags: Vec<String>,
    pub address: Address,
    pub lines: Vec<Line>,
}

pub fn order(i: i64) -> Order {
    let line = |item: &str, cents, quantity| Line { item: item.into(), cents, quantity };
    Order {
        id: None,
        number: i,
        customer: format!("Customer {i}"),
        paid: i % 2 == 0,
        weight: i as f64 / 8.0,
        placed: DateTime::from_millis((1_790_000_000 + i) * 1000),
        tags: vec!["takeaway".into(), "montreal".into()],
        address: Address { street: format!("{} rue Saint-Denis", i % 9000), city: "Montreal".into(), postal_code: "H2X 3K8".into() },
        lines: vec![line("latte", 525, 1 + i % 3), line("croissant", 375, 2)],
    }
}

pub fn orders(n: i64) -> Vec<Order> {
    (0..n).map(order).collect()
}

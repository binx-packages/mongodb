package main

import (
	"fmt"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
)

type Address struct {
	Street     string `bson:"street"`
	City       string `bson:"city"`
	PostalCode string `bson:"postal_code"`
}

type Line struct {
	Item     string `bson:"item"`
	Cents    int    `bson:"cents"`
	Quantity int    `bson:"quantity"`
}

type Order struct {
	ID       bson.ObjectID `bson:"_id,omitempty"`
	Number   int           `bson:"number"`
	Customer string        `bson:"customer"`
	Paid     bool          `bson:"paid"`
	Weight   float64       `bson:"weight"`
	Placed   time.Time     `bson:"placed"`
	Tags     []string      `bson:"tags"`
	Address  Address       `bson:"address"`
	Lines    []Line        `bson:"lines"`
}

func order(i int) Order {
	return Order{
		Number: i, Customer: fmt.Sprintf("Customer %d", i), Paid: i%2 == 0, Weight: float64(i) / 8,
		Placed: time.Unix(1790000000+int64(i), 0), Tags: []string{"takeaway", "montreal"},
		Address: Address{fmt.Sprintf("%d rue Saint-Denis", i%9000), "Montreal", "H2X 3K8"},
		Lines:   []Line{{"latte", 525, 1 + i%3}, {"croissant", 375, 2}},
	}
}

func orders(n int) []Order {
	out := make([]Order, n)
	for i := range out {
		out[i] = order(i)
	}
	return out
}

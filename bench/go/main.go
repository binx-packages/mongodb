// The same work as ../speed.bx, with the official Go driver.
package main

import (
	"context"
	"fmt"
	"os"
	"sync"
	"sync/atomic"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

const (
	single  = 500
	bulk    = 10_000
	finds   = 1_000
	workers = 64
	each    = 200
	all     = 100_000
)

func show(name string, since time.Time, n, answer int) {
	fmt.Printf("%s|Go|%d|%d\n", name, time.Since(since).Nanoseconds()/int64(n), answer)
}

func must[T any](v T, err error) T {
	check(err)
	return v
}

func check(err error) {
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}

func bsonAlone() {
	list := orders(bulk)
	for range 10 {
		t := time.Now()
		data := make([][]byte, 0, bulk)
		for i := range list {
			data = append(data, must(bson.Marshal(&list[i])))
		}
		show("BSON: a type written", t, bulk, len(data))

		t = time.Now()
		total := 0
		for _, d := range data {
			var o Order
			check(bson.Unmarshal(d, &o))
			total += o.Number
		}
		show("BSON: a type read", t, bulk, total)

		t = time.Now()
		docs := make([]bson.D, 0, bulk)
		for _, d := range data {
			var o bson.D
			check(bson.Unmarshal(d, &o))
			docs = append(docs, o)
		}
		show("BSON: a free document read", t, bulk, len(docs))

		t = time.Now()
		n := 0
		for _, d := range docs {
			if len(must(bson.Marshal(d))) > 0 {
				n++
			}
		}
		show("BSON: a free document written", t, bulk, n)
	}
}

func withServer(uri string) {
	ctx := context.Background()
	client := must(mongo.Connect(options.Client().ApplyURI(uri)))
	db := client.Database("bench_go")
	check(db.Drop(ctx))
	there := db.Collection("orders")

	for range 4 {
		t := time.Now()
		for i := range single {
			o := order(i)
			must(there.InsertOne(ctx, &o))
		}
		show("insert one", t, single, single)
	}
	check(there.Drop(ctx))

	var ids []any
	list := orders(bulk)
	for range 4 {
		check(there.Drop(ctx))
		t := time.Now()
		ids = must(there.InsertMany(ctx, list)).InsertedIDs
		show("insert 10,000 at once", t, bulk, len(ids))
	}

	find := func(i int) int {
		var o Order
		check(there.FindOne(ctx, bson.D{{Key: "_id", Value: ids[i%len(ids)]}}).Decode(&o))
		return len(o.Lines)
	}
	for range 4 {
		t := time.Now()
		total := 0
		for i := range finds {
			total += find(i * 7)
		}
		show("find by id, 1 process", t, finds, total)
	}

	for range 4 {
		t := time.Now()
		var total atomic.Int64
		var wait sync.WaitGroup
		for w := range workers {
			wait.Go(func() {
				n := 0
				for i := range each {
					n += find(w*101 + i*37)
				}
				total.Add(int64(n))
			})
		}
		wait.Wait()
		show("find by id, 64 processes", t, workers*each, int(total.Load()))
	}

	for range all/bulk - 1 {
		must(there.InsertMany(ctx, list))
	}
	for range 3 {
		t := time.Now()
		var out []Order
		check(must(there.Find(ctx, bson.D{})).All(ctx, &out))
		show("read 100,000 into a type", t, all, len(out))
	}
	check(db.Drop(ctx))
	check(client.Disconnect(ctx))
}

func main() {
	if uri := os.Getenv("MONGO_URI"); uri != "" {
		withServer(uri)
	} else {
		bsonAlone()
	}
}

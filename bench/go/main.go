package main

import (
	"fmt"
	"os"
	"slices"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
)

const rounds = 40

func show(name string, times []time.Duration, n int) {
	slices.Sort(times)
	fmt.Printf("%s best %d middle %d\n", name, times[0].Nanoseconds()/int64(n), times[len(times)/2].Nanoseconds()/int64(n))
}

func must[T any](v T, err error) T {
	if err != nil {
		fmt.Println(err)
		os.Exit(1)
	}
	return v
}

func bsonAlone() {
	const n = 10_000
	list := orders(n)
	var encode, decode, free, freeWrite []time.Duration
	size := 0
	for range rounds {
		t := time.Now()
		data := make([][]byte, 0, n)
		for i := range list {
			data = append(data, must(bson.Marshal(&list[i])))
		}
		encode = append(encode, time.Since(t))
		size = len(data[0])

		t = time.Now()
		total := 0
		for _, d := range data {
			var o Order
			if err := bson.Unmarshal(d, &o); err != nil {
				panic(err)
			}
			total += o.Number
		}
		decode = append(decode, time.Since(t))

		t = time.Now()
		docs := make([]bson.D, 0, n)
		for _, d := range data {
			var o bson.D
			if err := bson.Unmarshal(d, &o); err != nil {
				panic(err)
			}
			docs = append(docs, o)
		}
		free = append(free, time.Since(t))

		t = time.Now()
		for _, d := range docs {
			total += len(must(bson.Marshal(d)))
		}
		freeWrite = append(freeWrite, time.Since(t))
	}
	fmt.Printf("%d bytes each; nanoseconds for one document\n", size)
	show("bson_encode_type", encode, n)
	show("bson_decode_type", decode, n)
	show("bson_encode_free", freeWrite, n)
	show("bson_decode_free", free, n)
}

func main() {
	if len(os.Args) > 1 && os.Args[1] == "bson" {
		bsonAlone()
	}
}

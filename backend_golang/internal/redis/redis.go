package redis

import (
	"context"
	"fmt"
	"log"
	"os"
	"strconv"
	"time"

	"aureader/backend/config"

	"github.com/redis/go-redis/v9"
)

var Client *redis.Client

// Connect creates and validates a high-concurrency Redis client from config.
// Jika Redis sempat mengalami gangguan jaringan saat boot, server tetap hidup
// (degraded mode dengan L1 in-memory cache) agar zero downtime terjaga.
func Connect(cfg *config.Config) *redis.Client {
	addr := fmt.Sprintf("%s:%s", cfg.RedisHost, cfg.RedisPort)
	poolSize := 64
	if raw := os.Getenv("REDIS_POOL_SIZE"); raw != "" {
		if v, err := strconv.Atoi(raw); err == nil && v > 0 {
			poolSize = v
		}
	}

	client := redis.NewClient(&redis.Options{
		Addr:         addr,
		Password:     cfg.RedisPassword,
		DB:           cfg.RedisDB,
		DialTimeout:  2 * time.Second,
		ReadTimeout:  1500 * time.Millisecond,
		WriteTimeout: 1500 * time.Millisecond,
		PoolTimeout:  2 * time.Second,
		PoolSize:     poolSize,
		MinIdleConns: 8,
		MaxRetries:   1,
	})

	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Second)
	defer cancel()

	if err := client.Ping(ctx).Err(); err != nil {
		log.Printf("[REDIS] Warning - Redis belum merespons di %s (%v); berjalan dengan L1 memory fallback anti-downtime", addr, err)
	} else {
		log.Printf("[REDIS] Connected - %s db=%d poolSize=%d", addr, cfg.RedisDB, poolSize)
	}

	Client = client
	return client
}

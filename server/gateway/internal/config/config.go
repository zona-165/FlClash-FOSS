package config

import (
	"os"
	"strconv"
)

// Config 从环境变量加载(见 .env.example)
type Config struct {
	Listen string

	DBDSN     string
	RedisAddr string
	RedisPass string

	V2boardBase   string // 内网 v2board 地址
	AllowedUAPref string // 允许的客户端 UA 前缀

	ClientHMACSecret string
	SignSkew         int64 // 时间戳误差(秒)
	NonceTTL         int   // nonce 缓存(秒)

	DefMaxDevices int
	DefMaxIPs     int
	DefIPWindow   int
}

func Load() *Config {
	return &Config{
		Listen:           env("GW_LISTEN", ":8080"),
		DBDSN:            env("GW_DB_DSN", ""),
		RedisAddr:        env("GW_REDIS_ADDR", "redis:6379"),
		RedisPass:        env("REDIS_PASSWORD", ""),
		V2boardBase:      env("V2BOARD_INTERNAL_BASE", "http://v2board"),
		AllowedUAPref:    env("GW_ALLOWED_UA_PREFIX", "xlcloud/"),
		ClientHMACSecret: env("GW_CLIENT_HMAC_SECRET", ""),
		SignSkew:         int64(envInt("GW_SIGN_SKEW", 300)),
		NonceTTL:         envInt("GW_NONCE_TTL", 600),
		DefMaxDevices:    envInt("GW_DEFAULT_MAX_DEVICES", 4),
		DefMaxIPs:        envInt("GW_DEFAULT_MAX_IPS", 6),
		DefIPWindow:      envInt("GW_DEFAULT_IP_WINDOW", 86400),
	}
}

func env(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func envInt(k string, def int) int {
	if v := os.Getenv(k); v != "" {
		if n, err := strconv.Atoi(v); err == nil {
			return n
		}
	}
	return def
}

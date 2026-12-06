package middleware

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/redis/go-redis/v9"

	"xlcloud/gateway/internal/config"
)

// 客户端请求头约定(见 README 接口契约):
//   User-Agent : xlcloud/<version>
//   X-Device-Id: 设备指纹
//   X-Timestamp: unix 秒
//   X-Nonce    : 随机串
//   X-Sign     : hex(HMAC-SHA256(secret, method + "\n" + path + "\n" + ts + "\n" + nonce + "\n" + deviceId))

// VerifyClient 校验 UA + 签名 + 时间戳 + nonce(防重放)
func VerifyClient(cfg *config.Config, rdb *redis.Client) gin.HandlerFunc {
	secret := []byte(cfg.ClientHMACSecret)
	return func(c *gin.Context) {
		ua := c.GetHeader("User-Agent")
		if cfg.AllowedUAPref != "" && !strings.HasPrefix(ua, cfg.AllowedUAPref) {
			reject(c, "ua_reject")
			return
		}

		deviceID := c.GetHeader("X-Device-Id")
		tsStr := c.GetHeader("X-Timestamp")
		nonce := c.GetHeader("X-Nonce")
		sign := c.GetHeader("X-Sign")
		if deviceID == "" || tsStr == "" || nonce == "" || sign == "" {
			reject(c, "bad_sign")
			return
		}

		ts, err := strconv.ParseInt(tsStr, 10, 64)
		if err != nil || abs(time.Now().Unix()-ts) > cfg.SignSkew {
			reject(c, "bad_sign")
			return
		}

		mac := hmac.New(sha256.New, secret)
		mac.Write([]byte(c.Request.Method + "\n" + c.Request.URL.Path + "\n" + tsStr + "\n" + nonce + "\n" + deviceID))
		if !hmac.Equal([]byte(hex.EncodeToString(mac.Sum(nil))), []byte(sign)) {
			reject(c, "bad_sign")
			return
		}

		// nonce 防重放
		ctx := context.Background()
		key := "nonce:" + deviceID + ":" + nonce
		ok, err := rdb.SetNX(ctx, key, 1, time.Duration(cfg.NonceTTL)*time.Second).Result()
		if err != nil || !ok {
			reject(c, "replay")
			return
		}

		c.Set("device_id", deviceID)
		c.Next()
	}
}

func reject(c *gin.Context, reason string) {
	c.Set("reject_reason", reason)
	c.AbortWithStatusJSON(http.StatusForbidden, gin.H{"error": "forbidden"})
}

func abs(x int64) int64 {
	if x < 0 {
		return -x
	}
	return x
}

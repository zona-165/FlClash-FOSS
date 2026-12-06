package main

import (
	"log"

	"github.com/gin-gonic/gin"

	"xlcloud/gateway/internal/config"
	"xlcloud/gateway/internal/handler"
	"xlcloud/gateway/internal/middleware"
	"xlcloud/gateway/internal/store"
)

func main() {
	cfg := config.Load()
	if cfg.ClientHMACSecret == "" {
		log.Fatal("GW_CLIENT_HMAC_SECRET is required")
	}

	st, err := store.New(cfg.DBDSN, cfg.RedisAddr, cfg.RedisPass)
	if err != nil {
		log.Fatalf("store init: %v", err)
	}

	r := gin.New()
	r.Use(gin.Recovery())

	sub := handler.NewSubscribe(cfg, st)
	tok := handler.NewToken(st)

	// 对客户端: 订阅入口, 必须过签名/UA 校验
	r.GET("/sub/:token", middleware.VerifyClient(cfg, st.RDB), sub.Handle)

	// 内部接口(仅内网/带内部密钥, 由 nginx 限制来源): 登录后签发短 token
	internal := r.Group("/internal")
	// TODO: internal.Use(middleware.InternalAuth(cfg))
	internal.POST("/token/issue", tok.Issue)

	r.GET("/healthz", func(c *gin.Context) { c.String(200, "ok") })

	log.Printf("gateway listening on %s", cfg.Listen)
	if err := r.Run(cfg.Listen); err != nil {
		log.Fatal(err)
	}
}

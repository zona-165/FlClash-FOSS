package handler

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"

	"xlcloud/gateway/internal/config"
	"xlcloud/gateway/internal/device"
	"xlcloud/gateway/internal/store"
)

type Subscribe struct {
	Cfg   *config.Config
	Store *store.Store
	HTTP  *http.Client
}

func NewSubscribe(cfg *config.Config, s *store.Store) *Subscribe {
	return &Subscribe{Cfg: cfg, Store: s, HTTP: &http.Client{Timeout: 15 * time.Second}}
}

// Handle GET /sub/:token   (已过 VerifyClient 中间件)
// 流程: 黑名单 -> 查 token -> 设备绑定 -> IP/并发限制 -> 内网取真实订阅 -> 返回
func (h *Subscribe) Handle(c *gin.Context) {
	ctx := c.Request.Context()
	token := c.Param("token")
	ip := c.ClientIP()
	deviceID, _ := c.Get("device_id")
	devID, _ := deviceID.(string)

	if h.Store.IsIPBlocked(ctx, ip) {
		h.deny(c, 0, token, devID, ip, "ip_block")
		return
	}

	st, err := h.Store.LookupSubToken(ctx, token)
	if err != nil {
		h.deny(c, 0, token, devID, ip, "no_token")
		return
	}
	if st.Revoked {
		h.deny(c, st.UserID, token, devID, ip, "revoked")
		return
	}
	if st.ExpiresAt.Valid && st.ExpiresAt.Int64 < time.Now().Unix() {
		h.deny(c, st.UserID, token, devID, ip, "expired")
		return
	}

	rule := h.Store.ResolveRule(ctx, st.UserID, store.Rule{
		MaxDevices: h.Cfg.DefMaxDevices,
		MaxIPs:     h.Cfg.DefMaxIPs,
		IPWindow:   h.Cfg.DefIPWindow,
	})

	// 设备绑定
	switch err := device.EnsureBound(ctx, h.Store, st.UserID, devID,
		c.GetHeader("X-Device-Name"), c.GetHeader("X-Platform"), rule.MaxDevices); err {
	case nil:
	case device.ErrDeviceLimit:
		h.deny(c, st.UserID, token, devID, ip, "dev_limit")
		return
	case device.ErrDeviceBanned:
		h.deny(c, st.UserID, token, devID, ip, "dev_banned")
		return
	default:
		h.deny(c, st.UserID, token, devID, ip, "err")
		return
	}

	// IP 数限制: 窗口内独立 IP 集合
	if rule.MaxIPs > 0 {
		key := fmt.Sprintf("subip:%s", token)
		pipe := h.Store.RDB.TxPipeline()
		pipe.SAdd(ctx, key, ip)
		pipe.Expire(ctx, key, time.Duration(rule.IPWindow)*time.Second)
		card := pipe.SCard(ctx, key)
		if _, err := pipe.Exec(ctx); err == nil && card.Val() > int64(rule.MaxIPs) {
			// 超限: 记录, 可在管理面板决定是否自动封
			h.deny(c, st.UserID, token, devID, ip, "ip_limit")
			return
		}
	}

	// 并发限制(可选)
	if rule.MaxConcurrent > 0 {
		ckey := fmt.Sprintf("subcc:%s", token)
		n, _ := h.Store.RDB.Incr(ctx, ckey).Result()
		h.Store.RDB.Expire(ctx, ckey, 30*time.Second)
		defer h.Store.RDB.Decr(ctx, ckey)
		if n > int64(rule.MaxConcurrent) {
			h.deny(c, st.UserID, token, devID, ip, "cc_limit")
			return
		}
	}

	// 内网取真实订阅; 真实 token 不出内网
	body, ctype, status, err := h.fetchUpstream(ctx, st.RealToken, c.GetHeader("User-Agent"))
	if err != nil || status >= 400 {
		h.deny(c, st.UserID, token, devID, ip, "upstream_err")
		return
	}

	h.Store.Log(ctx, st.UserID, token, devID, ip, c.GetHeader("User-Agent"), c.Request.URL.Path, "ok")
	c.Data(http.StatusOK, ctype, body)
}

// fetchUpstream 内网请求 v2board 真实订阅接口
// v2board 订阅: GET {base}/api/v1/client/subscribe?token={realToken}&flag=clash
func (h *Subscribe) fetchUpstream(ctx context.Context, realToken, ua string) ([]byte, string, int, error) {
	url := fmt.Sprintf("%s/api/v1/client/subscribe?token=%s&flag=clash", h.Cfg.V2boardBase, realToken)
	req, _ := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	req.Header.Set("User-Agent", ua) // 透传给 v2board, 使其按 clash 返回
	resp, err := h.HTTP.Do(req)
	if err != nil {
		return nil, "", 0, err
	}
	defer resp.Body.Close()
	b, err := io.ReadAll(resp.Body)
	ct := resp.Header.Get("Content-Type")
	if ct == "" {
		ct = "text/plain; charset=utf-8"
	}
	return b, ct, resp.StatusCode, err
}

func (h *Subscribe) deny(c *gin.Context, uid uint64, token, dev, ip, reason string) {
	h.Store.Log(context.Background(), uid, token, dev, ip, c.GetHeader("User-Agent"), c.Request.URL.Path, reason)
	c.AbortWithStatusJSON(http.StatusForbidden, gin.H{"error": reason})
}

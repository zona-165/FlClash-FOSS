package handler

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"

	"xlcloud/gateway/internal/store"
)

type Token struct{ Store *store.Store }

func NewToken(s *store.Store) *Token { return &Token{Store: s} }

// Issue POST /internal/token/issue
// 由客户端登录成功后调用(登录本身走 v2board), 入参: user_id + v2board 真实订阅 token
// 返回下发给客户端的短 token。真实 token 只存服务端。
//
// 安全: 该接口只在内网/带内部密钥时可调, 不直接对公网开放。
func (t *Token) Issue(c *gin.Context) {
	var in struct {
		UserID    uint64 `json:"user_id"`
		RealToken string `json:"real_token"`
		TTL       int64  `json:"ttl"` // 0 = 不过期
	}
	if err := c.ShouldBindJSON(&in); err != nil || in.UserID == 0 || in.RealToken == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "bad_request"})
		return
	}
	tok := randToken()
	var expires any
	if in.TTL > 0 {
		expires = time.Now().Unix() + in.TTL
	} else {
		expires = nil
	}
	_, err := t.Store.DB.ExecContext(c.Request.Context(),
		`INSERT INTO gw_sub_token (user_id, token, real_token, version, revoked, created_at, expires_at)
		 VALUES (?,?,?,1,0,?,?)`, in.UserID, tok, in.RealToken, time.Now().Unix(), expires)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "db"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"token": tok})
}

// Rotate 轮换: 作废旧 token, 发新 token(保留 real_token 映射)
// TODO: 供管理面板和定时任务调用
func (t *Token) Rotate(ctx context.Context, userID uint64) (string, error) {
	tok := randToken()
	_, err := t.Store.DB.ExecContext(ctx,
		`UPDATE gw_sub_token SET revoked=1 WHERE user_id=? AND revoked=0`, userID)
	if err != nil {
		return "", err
	}
	// 新 token 复用该用户最近的 real_token; 简化示例, 实际按业务取
	return tok, nil
}

func randToken() string {
	b := make([]byte, 32)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

package store

import (
	"context"
	"database/sql"
	"time"

	_ "github.com/go-sql-driver/mysql"
	"github.com/redis/go-redis/v9"
)

// Store 封装 MySQL + Redis
type Store struct {
	DB  *sql.DB
	RDB *redis.Client
}

func New(dsn, redisAddr, redisPass string) (*Store, error) {
	db, err := sql.Open("mysql", dsn)
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(50)
	db.SetConnMaxLifetime(time.Hour)
	if err := db.Ping(); err != nil {
		return nil, err
	}
	rdb := redis.NewClient(&redis.Options{Addr: redisAddr, Password: redisPass})
	if err := rdb.Ping(context.Background()).Err(); err != nil {
		return nil, err
	}
	return &Store{DB: db, RDB: rdb}, nil
}

// ---- 订阅 token ----

type SubToken struct {
	UserID    uint64
	Token     string
	RealToken string
	Version   int
	Revoked   bool
	ExpiresAt sql.NullInt64
}

// LookupSubToken 按客户端短 token 查映射
func (s *Store) LookupSubToken(ctx context.Context, token string) (*SubToken, error) {
	row := s.DB.QueryRowContext(ctx,
		`SELECT user_id, token, real_token, version, revoked, expires_at
		   FROM gw_sub_token WHERE token = ?`, token)
	var t SubToken
	if err := row.Scan(&t.UserID, &t.Token, &t.RealToken, &t.Version, &t.Revoked, &t.ExpiresAt); err != nil {
		return nil, err
	}
	return &t, nil
}

// ---- 规则 (全局默认 + 用户/套餐覆盖) ----

type Rule struct {
	MaxDevices    int
	MaxIPs        int
	MaxConcurrent int
	IPWindow      int
}

// ResolveRule 优先级: user > plan > global
// TODO: planID 需从 v2board 用户表查其套餐; 先按 user/global 两级实现
func (s *Store) ResolveRule(ctx context.Context, userID uint64, def Rule) Rule {
	r := def
	row := s.DB.QueryRowContext(ctx,
		`SELECT max_devices, max_ips, max_concurrent, ip_window
		   FROM gw_rule
		  WHERE (scope='user' AND scope_id=?) OR (scope='global' AND scope_id=0)
		  ORDER BY FIELD(scope,'user','global') LIMIT 1`, userID)
	_ = row.Scan(&r.MaxDevices, &r.MaxIPs, &r.MaxConcurrent, &r.IPWindow)
	return r
}

func (s *Store) Log(ctx context.Context, userID uint64, token, deviceID, ip, ua, path, result string) {
	_, _ = s.DB.ExecContext(ctx,
		`INSERT INTO gw_access_log (user_id, token, device_id, ip, ua, path, result, ts)
		 VALUES (?,?,?,?,?,?,?,?)`,
		userID, token, deviceID, ip, ua, path, result, time.Now().Unix())
}

func (s *Store) IsIPBlocked(ctx context.Context, ip string) bool {
	row := s.DB.QueryRowContext(ctx,
		`SELECT until FROM gw_ip_block WHERE ip=?`, ip)
	var until int64
	if err := row.Scan(&until); err != nil {
		return false
	}
	return until == 0 || until > time.Now().Unix()
}

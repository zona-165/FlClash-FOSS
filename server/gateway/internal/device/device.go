package device

import (
	"context"
	"database/sql"
	"errors"
	"time"

	"xlcloud/gateway/internal/store"
)

var ErrDeviceLimit = errors.New("device limit reached")
var ErrDeviceBanned = errors.New("device banned")

// EnsureBound 确认设备已绑定; 未绑定则在未超限时绑定, 超限返回 ErrDeviceLimit
func EnsureBound(ctx context.Context, s *store.Store, userID uint64, deviceID, name, platform string, maxDevices int) error {
	now := time.Now().Unix()

	// 已存在?
	var status int
	row := s.DB.QueryRowContext(ctx,
		`SELECT status FROM gw_device WHERE user_id=? AND device_id=?`, userID, deviceID)
	switch err := row.Scan(&status); err {
	case nil:
		if status == 0 {
			return ErrDeviceBanned
		}
		_, _ = s.DB.ExecContext(ctx,
			`UPDATE gw_device SET last_seen=? WHERE user_id=? AND device_id=?`, now, userID, deviceID)
		return nil
	case sql.ErrNoRows:
		// 未绑定, 检查数量
	default:
		return err
	}

	var cnt int
	_ = s.DB.QueryRowContext(ctx,
		`SELECT COUNT(*) FROM gw_device WHERE user_id=? AND status=1`, userID).Scan(&cnt)
	if cnt >= maxDevices {
		return ErrDeviceLimit
	}

	_, err := s.DB.ExecContext(ctx,
		`INSERT INTO gw_device (user_id, device_id, device_name, platform, status, first_seen, last_seen)
		 VALUES (?,?,?,?,1,?,?)`, userID, deviceID, name, platform, now, now)
	return err
}

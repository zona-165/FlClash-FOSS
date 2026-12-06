package main

// 独立管理面板后端(骨架)。与网关共用 gateway 库 + Redis。
// 提供: 管理员登录、设备管理、token 吊销/轮换、规则配置、访问日志、IP 封禁。
// 前端: admin/web 下的静态页面(Vue/原生皆可), 由本服务或 nginx 托管。

import (
	"database/sql"
	"log"
	"net/http"
	"os"
	"time"

	_ "github.com/go-sql-driver/mysql"
	"github.com/gin-gonic/gin"
)

type App struct{ DB *sql.DB }

func main() {
	db, err := sql.Open("mysql", os.Getenv("GW_DB_DSN"))
	if err != nil {
		log.Fatal(err)
	}
	if err := db.Ping(); err != nil {
		log.Fatal(err)
	}
	app := &App{DB: db}

	r := gin.New()
	r.Use(gin.Recovery())

	r.POST("/api/login", app.login)         // 返回 JWT
	r.GET("/healthz", func(c *gin.Context) { c.String(200, "ok") })

	auth := r.Group("/api", app.requireAuth) // TODO: JWT 校验中间件
	{
		// 设备
		auth.GET("/devices", app.listDevices)        // ?user_id=
		auth.POST("/devices/:id/unbind", app.todo)   // 解绑
		auth.POST("/devices/:id/ban", app.todo)      // 封禁
		// token
		auth.POST("/tokens/:user_id/revoke", app.todo)
		auth.POST("/tokens/:user_id/rotate", app.todo)
		// 规则 (全局 / 按用户 / 按套餐, 设备数等)
		auth.GET("/rules", app.todo)
		auth.POST("/rules", app.todo)
		// 日志 / IP
		auth.GET("/logs", app.todo)
		auth.POST("/ip/block", app.todo)
	}

	// 托管静态前端
	r.Static("/admin", "./web")

	listen := os.Getenv("ADMIN_LISTEN")
	if listen == "" {
		listen = ":8090"
	}
	log.Printf("admin listening on %s", listen)
	r.Run(listen)
}

// ---- 示例实现: 设备列表 ----
func (a *App) listDevices(c *gin.Context) {
	userID := c.Query("user_id")
	rows, err := a.DB.Query(
		`SELECT id, user_id, device_id, device_name, platform, status, first_seen, last_seen
		   FROM gw_device WHERE (?='' OR user_id=?) ORDER BY last_seen DESC LIMIT 200`, userID, userID)
	if err != nil {
		c.JSON(500, gin.H{"error": "db"})
		return
	}
	defer rows.Close()
	var out []gin.H
	for rows.Next() {
		var id, uid, fs, ls int64
		var did, name, plat string
		var status int
		rows.Scan(&id, &uid, &did, &name, &plat, &status, &fs, &ls)
		out = append(out, gin.H{"id": id, "user_id": uid, "device_id": did,
			"name": name, "platform": plat, "status": status,
			"first_seen": time.Unix(fs, 0), "last_seen": time.Unix(ls, 0)})
	}
	c.JSON(200, gin.H{"data": out})
}

// ---- 占位 ----
func (a *App) login(c *gin.Context)       { c.JSON(http.StatusNotImplemented, gin.H{"todo": "login+jwt"}) }
func (a *App) requireAuth(c *gin.Context) { c.Next() } // TODO: 校验 JWT
func (a *App) todo(c *gin.Context)        { c.JSON(http.StatusNotImplemented, gin.H{"todo": c.FullPath()}) }

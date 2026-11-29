
import { Router } from 'express';
import bcrypt from 'bcryptjs';
import jwt from 'jsonwebtoken';

import { getPool, sql } from '../config/database.js';

const router = Router();

// POST /api/auth/register
router.post('/register', async (req, res) => {
  try {
    const { fullName, email, password } = req.body ?? {};

    // 1. Validate input
    if (
      typeof fullName !== 'string' ||
      typeof email !== 'string' ||
      typeof password !== 'string'
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Vui lòng nhập đầy đủ thông tin.',
      });
    }

    const name = fullName.trim();
    const normalizedEmail = email.trim().toLowerCase();

    if (!name || name.length > 200) {
      return res.status(400).json({
        status: 'error',
        message: 'Họ tên không hợp lệ.',
      });
    }

    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(normalizedEmail) ||
        normalizedEmail.length > 320) {
      return res.status(400).json({
        status: 'error',
        message: 'Email không hợp lệ.',
      });
    }

    if (password.length < 8 || password.length > 128) {
      return res.status(400).json({
        status: 'error',
        message: 'Mật khẩu phải từ 8 đến 128 ký tự.',
      });
    }

    if (!process.env.JWT_SECRET) {
      throw new Error('JWT_SECRET is not configured');
    }

    // 2. Hash password
    const passwordHash = await bcrypt.hash(password, 12);

    // 3. Insert user into SQL Server
    const pool = await getPool();

    const result = await pool.request()
      .input('email', sql.VarChar(320), normalizedEmail)
      .input('fullName', sql.VarChar(200), name)
      .input('passwordHash', sql.NVarChar(sql.MAX), passwordHash)
      .query(`
        INSERT INTO assetone.app_user (
          email,
          full_name,
          password_hash
        )
        OUTPUT
          INSERTED.user_id AS userId,
          INSERTED.email AS email,
          INSERTED.full_name AS fullName,
          INSERTED.status AS status
        VALUES (
          @email,
          @fullName,
          @passwordHash
        );
      `);

    const user = result.recordset[0];

    // 4. Create access token
    const accessToken = jwt.sign(
      {
        sub: user.userId,
        email: user.email,
      },
      process.env.JWT_SECRET,
      {
        expiresIn: process.env.JWT_ACCESS_TOKEN_TTL || '15m',
        issuer: 'assetone-api',
        audience: 'assetone-mobile',
      }
    );

    // 5. Return result
    return res.status(201).json({
      status: 'success',
      message: 'Đăng ký tài khoản thành công.',
      data: {
        user,
        accessToken,
      },
    });

  } catch (error) {
    const errorNumber =
      error.number ?? error.originalError?.info?.number;

    // Duplicate email
    if (errorNumber === 2601 || errorNumber === 2627) {
      return res.status(409).json({
        status: 'error',
        message: 'Email đã được đăng ký.',
      });
    }

    console.error('Register error:', error);

    return res.status(500).json({
      status: 'error',
      message: 'Không thể đăng ký tài khoản.',
    });
  }
});

// POST /api/auth/login
router.post('/login', async (req, res) => {
  try {
    const { email, password } = req.body ?? {};

    if (
      typeof email !== 'string' ||
      typeof password !== 'string' ||
      !email.trim() ||
      !password
    ) {
      return res.status(400).json({
        status: 'error',
        message: 'Vui lòng nhập email và mật khẩu.',
      });
    }

    const normalizedEmail = email.trim().toLowerCase();

    const pool = await getPool();

    const result = await pool.request()
      .input('email', sql.VarChar(320), normalizedEmail)
      .query(`
        SELECT TOP (1)
          user_id AS userId,
          email,
          full_name AS fullName,
          password_hash AS passwordHash,
          status
        FROM assetone.app_user
        WHERE email = @email;
      `);

    const user = result.recordset[0];

    if (
      !user ||
      !user.passwordHash ||
      !(await bcrypt.compare(password, user.passwordHash))
    ) {
      return res.status(401).json({
        status: 'error',
        message: 'Email hoặc mật khẩu không đúng.',
      });
    }

    if (user.status !== 'active') {
      return res.status(403).json({
        status: 'error',
        message: 'Tài khoản hiện không hoạt động.',
      });
    }

    if (!process.env.JWT_SECRET) {
      throw new Error('JWT_SECRET is not configured');
    }

    const accessToken = jwt.sign(
      {
        sub: user.userId,
        email: user.email,
      },
      process.env.JWT_SECRET,
      {
        expiresIn: process.env.JWT_ACCESS_TOKEN_TTL || '15m',
        issuer: 'assetone-api',
        audience: 'assetone-mobile',
      }
    );

    return res.json({
      status: 'success',
      message: 'Đăng nhập thành công.',
      data: {
        user: {
          userId: user.userId,
          email: user.email,
          fullName: user.fullName,
          status: user.status,
        },
        accessToken,
      },
    });

  } catch (error) {
    console.error('Login error:', error);

    return res.status(500).json({
      status: 'error',
      message: 'Không thể đăng nhập.',
    });
  }
});


export default router;

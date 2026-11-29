
import { Router } from 'express';

import { requireAuth } from '../middleware/auth.middleware.js';
import { getAssets } from '../controllers/assets.controller.js';

const router = Router();

// GET /api/assets
// Require valid JWT before accessing assets.
router.get('/', requireAuth, getAssets);

export default router;

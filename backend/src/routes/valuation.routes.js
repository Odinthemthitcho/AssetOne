import { Router } from 'express';
import { requireAuth } from '../middleware/auth.middleware.js';
import { throttle } from '../services/credentials.js';
import { estimateProperty, propertyRequest } from '../services/property-valuation.js';
import {
  estimateVehicle, vehicleIdentity, vehicleRequest, vehicleVariants,
} from '../services/vehicle-valuation.js';

const router = Router();
router.use(requireAuth, throttle(24));

function estimator(path, schema, run) {
  router.post(path, async (req, res) => {
    const result = schema.safeParse(req.body);
    if (!result.success) {
      return res.status(400).json({ message: 'Kiểm tra thông tin tài sản cần tra giá.' });
    }
    res.json({ data: await run(result.data) });
  });
}

estimator('/vehicle/variants', vehicleIdentity, vehicleVariants);
estimator('/vehicle', vehicleRequest, estimateVehicle);
estimator('/property', propertyRequest, estimateProperty);
export default router;

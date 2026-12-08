const fs = require('fs');
const path = require('path');
const { randomUUID } = require('crypto');
const multer = require('multer');
const router = require('express').Router();
const auth = require('../middleware/auth');
const authCtrl = require('../controllers/authController');
const groupCtrl = require('../controllers/groupController');
const collegeCtrl = require('../controllers/collegeController');
const syncCtrl = require('../controllers/syncController');
const HttpError = require('../utils/httpError');

// Материалы группы хранятся на диске: uploads/<group_id>/<uuid>.<ext>
const upload = multer({
  storage: multer.diskStorage({
    destination: (req, _file, cb) => {
      const dir = path.join(groupCtrl.UPLOAD_DIR, req.user.group_id || 'none');
      fs.mkdir(dir, { recursive: true }, (err) => cb(err, dir));
    },
    filename: (_req, file, cb) => cb(null, randomUUID() + path.extname(file.originalname).slice(0, 10)),
  }),
  limits: { fileSize: 25 * 1024 * 1024 },
});

// Файл сохраняем только если пользователь в группе.
const inGroup = (req, _res, next) =>
  req.user.group_id ? next() : next(new HttpError(404, 'Вы не состоите в группе'));

router.get('/health', (_req, res) => res.json({ status: 'ok', time: new Date().toISOString() }));

// Аутентификация (только SmartNation)
router.post('/auth/smartnation', authCtrl.loginSmartNation);
router.get('/auth/me', auth, authCtrl.me);
router.patch('/auth/me', auth, authCtrl.updateMe);

// SmartNation: оценки, статистика, задания
router.get('/smartnation/snapshot', auth, collegeCtrl.snapshot);
router.post('/smartnation/refresh', auth, collegeCtrl.refresh);

// Расписание колледжа и мероприятия университета
router.get('/timetable', auth, collegeCtrl.timetable);
router.get('/timetable/groups', collegeCtrl.timetableGroups);
router.get('/events', collegeCtrl.events);

// Группы (все участники равны)
router.post('/groups', auth, groupCtrl.create);
router.post('/groups/join', auth, groupCtrl.join);
router.post('/groups/leave', auth, groupCtrl.leave);
router.get('/groups/me', auth, groupCtrl.mine);
router.get('/groups/me/members', auth, groupCtrl.members);
router.get('/groups/me/homework', auth, groupCtrl.listHomework);
router.post('/groups/me/homework', auth, groupCtrl.createHomework);
router.patch('/groups/me/homework/:id', auth, groupCtrl.updateHomework);
router.delete('/groups/me/homework/:id', auth, groupCtrl.deleteHomework);
router.get('/groups/me/messages', auth, groupCtrl.listMessages);
router.post('/groups/me/messages', auth, groupCtrl.postMessage);
router.get('/groups/me/materials', auth, groupCtrl.listMaterials);
router.post('/groups/me/materials', auth, inGroup, upload.single('file'), groupCtrl.uploadMaterial);
router.get('/groups/me/materials/:id/download', auth, groupCtrl.downloadMaterial);
router.delete('/groups/me/materials/:id', auth, groupCtrl.deleteMaterial);

// Синхронизация
router.post('/sync', auth, syncCtrl.sync);

module.exports = router;

import 'package:intellekt_mobile/core/utils/readable_error.dart';
import 'package:intellekt_mobile/core/ui/motion.dart';
import 'package:flutter/material.dart';

import '../../core/constants/colors.dart';
import '../../models/faculty_model.dart';
import '../../models/faculty_task_model.dart';
import '../../repositories/faculty_task_repository.dart';

class TaskAssignmentScreen extends StatefulWidget {
  final String loginFacultyId;
  final FacultyTaskModel? task;

  const TaskAssignmentScreen({
    super.key,
    required this.loginFacultyId,
    this.task,
  });

  @override
  State<TaskAssignmentScreen> createState() => _TaskAssignmentScreenState();
}

class _TaskAssignmentScreenState extends State<TaskAssignmentScreen> {
  final FacultyTaskRepository _repository = FacultyTaskRepository();

  List<FacultyModel> _facultyList = <FacultyModel>[];
  List<String> _classOptions = <String>[];

  String? _facultyId;
  String? _className;
  String? _subjectName;
  String _taskType = 'Weekly';
  String _priority = 'Medium';
  DateTime? _dueDate;

  final TextEditingController _testCodeController = TextEditingController();
  final TextEditingController _totalNoteController = TextEditingController();
  final TextEditingController _otherTasksController = TextEditingController();

  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    if (task != null) {
      _facultyId = task.facultyId;
      _className = task.className;
      _subjectName = task.subjectName;
      _taskType = task.taskType;
      _priority = task.priority;
      _dueDate = task.dueDate == null ? null : DateTime.tryParse(task.dueDate!);
      _testCodeController.text = task.testCode;
      _totalNoteController.text = task.totalTestNote;
      _otherTasksController.text = task.otherTasks;
    }
    _loadOptions();
  }

  @override
  void dispose() {
    _testCodeController.dispose();
    _totalNoteController.dispose();
    _otherTasksController.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final facultyFuture = _repository.getFacultyList();
      final classFuture = _repository.getClassOptions();

      // Keep each request independent so one failed endpoint cannot erase
      // the other valid dropdown data.
      final faculty = await facultyFuture;
      if (!mounted) return;
      setState(() => _facultyList = faculty);

      final classes = await classFuture;
      if (!mounted) return;
      final availableClasses = [...classes];
      if (widget.task != null && !availableClasses.contains(widget.task!.className)) {
        availableClasses.add(widget.task!.className);
      }
      setState(() => _classOptions = availableClasses);

    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = readableError(e);
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(now.year + 5),
      initialDate: _dueDate ?? today,
    );

    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _assign() async {
    if (_facultyId == null || _facultyId!.isEmpty) {
      _showMessage('Please select Faculty Name');
      return;
    }

    if (_className == null || _className!.isEmpty) {
      _showMessage('Please select Class');
      return;
    }

    final isOthersClass =
        _className!.trim().toLowerCase() == 'others';

    if (_subjectName == null || _subjectName!.isEmpty) {
      _showMessage('Please select Subject');
      return;
    }

    if (isOthersClass) {
      if (_otherTasksController.text.trim().isEmpty) {
        _showMessage('Please enter Other Tasks for the Others class');
        return;
      }
    } else if (_totalNoteController.text.trim().isEmpty) {
      _showMessage('Please enter Total Test Note');
      return;
    }

    if (_taskType == 'Weekly' && _dueDate == null) {
      _showMessage('Please select Due Date');
      return;
    }

    final selectedFaculty = _facultyList.firstWhere(
      (faculty) => faculty.facultyId == _facultyId,
      orElse: () => const FacultyModel(
        facultyId: '',
        name: '',
        email: '',
        phone: '',
      ),
    );

    if (selectedFaculty.facultyId.isEmpty) {
      _showMessage('Selected faculty is no longer available.');
      return;
    }

    setState(() => _saving = true);

    try {
      if (widget.task == null) {
        await _repository.assignTask(
          loginFacultyId: widget.loginFacultyId.trim().toUpperCase(),
          facultyId: selectedFaculty.facultyId,
          facultyName: selectedFaculty.name,
          className: _className!,
          subjectName: _subjectName!,
          testCode: _testCodeController.text.trim(),
          totalTestNote: _totalNoteController.text.trim(),
          otherTasks: _otherTasksController.text.trim(),
          dueDate: _taskType == 'Daily' ? null : _formatDate(_dueDate!),
          priority: _taskType == 'Daily' ? 'High' : _priority,
          taskType: _taskType,
        );
      } else {
        await _repository.updateTaskDetails(
          taskId: widget.task!.id,
          loginFacultyId: widget.loginFacultyId,
          facultyId: selectedFaculty.facultyId,
          facultyName: selectedFaculty.name,
          className: _className!,
          subjectName: _subjectName!,
          testCode: _testCodeController.text.trim(),
          totalTestNote: _totalNoteController.text.trim(),
          otherTasks: _otherTasksController.text.trim(),
          dueDate: _taskType == 'Daily' ? null : _formatDate(_dueDate!),
          priority: _taskType == 'Daily' ? 'High' : _priority,
          taskType: _taskType,
        );
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showMessage(readableError(e));
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: GradientAppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.primary,
        elevation: 0,
        title: Text(
          widget.task == null ? 'Task Assignment' : 'Edit Task',
          style: TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: PageReveal(child: SafeArea(
        child: _loading
            ? const Center(
                child: AppLoader(color: AppColors.primary),
              )
            : _buildForm(),
      )),
    );
  }

  Widget _buildForm() {
    final matchingFaculty = _facultyList.where(
      (faculty) => faculty.facultyId == _facultyId,
    );
    final selectedFaculty = matchingFaculty.isEmpty
        ? null
        : matchingFaculty.first;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 36),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.task == null ? 'Assign a new task' : 'Edit assigned task',
            style: TextStyle(
              color: AppColors.primary,
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Select the faculty member and task details below.',
            style: TextStyle(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 22),
          if (_loadError != null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Text(_loadError!),
            ),
            const SizedBox(height: 16),
          ],
          _dropdown<FacultyModel>(
            label: 'Faculty Name *',
            value: selectedFaculty,
            items: _facultyList,
            display: (faculty) => '${faculty.name} (${faculty.facultyId})',
            onChanged: (faculty) => setState(
              () => _facultyId = faculty?.facultyId,
            ),
          ),
          _dropdown<String>(
            label: 'Class *',
            value: _className,
            items: _classOptions,
            onChanged: (value) => setState(() => _className = value),
          ),
          _dropdown<String>(
            label: 'Task Frequency *',
            value: _taskType,
            items: const ['Weekly', 'Daily'],
            enabled: widget.task == null,
            onChanged: (value) => setState(() {
              _taskType = value ?? 'Weekly';
              if (_taskType == 'Daily') {
                _priority = 'High';
                _dueDate = null;
              }
            }),
          ),
          _textField(
            controller: _testCodeController,
            label: 'Test Code (Optional)',
          ),
          _dropdown<String>(
            label: 'Subject *',
            value: _subjectName,
            items: const ['Maths', 'Physics', 'Other'],
            onChanged: (value) => setState(() => _subjectName = value),
          ),
          _textField(
            controller: _totalNoteController,
            label: _isOthersClass ? 'Total Test Note' : 'Total Test Note *',
          ),
          const SizedBox(height: 14),
          if (_taskType == 'Weekly') ...[
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickDueDate,
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Due Date *',
                  border: OutlineInputBorder(),
                  suffixIcon: Icon(Icons.calendar_today_outlined),
                ),
                child: Text(
                  _dueDate == null ? 'Select due date' : _formatDate(_dueDate!),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _dropdown<String>(
              label: 'Priority *',
              value: _priority,
              items: const ['High', 'Medium', 'Low'],
              onChanged: (value) => setState(
                () => _priority = value ?? 'Medium',
              ),
            ),
          ],
          _textField(
            controller: _otherTasksController,
            label: _isOthersClass ? 'Other Tasks *' : 'Other Tasks',
            maxLines: 5,
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton(
              onPressed: _saving ? null : _assign,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: AppLoader(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      widget.task == null ? 'Assign Task' : 'Save Changes',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _isOthersClass =>
      _className?.trim().toLowerCase() == 'others';

  Widget _textField({
    required TextEditingController controller,
    required String label,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required T? value,
    required List<T> items,
    required ValueChanged<T?> onChanged,
    String Function(T)? display,
    bool enabled = true,
  }) {
    final safeValue = items.contains(value) ? value : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: DropdownButtonFormField<T>(borderRadius: const BorderRadius.all(Radius.circular(16)), dropdownColor: Colors.white, 
        initialValue: safeValue,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: items
            .map(
              (item) => DropdownMenuItem<T>(
                value: item,
                child: Text(
                  display?.call(item) ?? item.toString(),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(),
        onChanged: enabled ? onChanged : null,
      ),
    );
  }
}

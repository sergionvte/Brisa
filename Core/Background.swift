/// Trabajo fuera del hilo principal que se detiene si ya no hace falta. Un `Task.detached` a secas
/// seguiría hasta el final aunque se salga de la pantalla que lo pidió.
func inBackground<T: Sendable>(_ priority: TaskPriority = .utility, _ work: @escaping @Sendable () -> T) async -> T {
    let task = Task.detached(priority: priority, operation: work)
    return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
}

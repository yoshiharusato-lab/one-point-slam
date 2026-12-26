class AddDay1AttendingToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :day1_attending, :boolean
  end
end
